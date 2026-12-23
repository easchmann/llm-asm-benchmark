.section .text
.globl cg

# System V calling convention:
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8 = b, r9 = x, stack args: work

# We'll use the following registers:
# rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15

# We'll compute:
# total = nx*ny*nz
# inner loop over grid points for vector ops, using AVX (YMM registers)

cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp                     # align stack (make room for saved work pointer)

    movq %rdi, %rax                   # nx
    imulq %rsi, %rax                  # nx*ny
    imulq %rdx, %rax                  # nx*ny*nz = total points
    movq %rax, %rbx                   # rbx = total = N

    # Load work pointer from stack (after 6 pushes + subq 8: offset 48+8=56)
    movq 56(%rsp), %rcx               # work pointer
    movq %rcx, %r14                   # r14 = work ptr

    # Precompute strides for neighbor access:
    # nz is stride for k (axis 0? Actually index = (i*ny + j)*nz + k)
    # So i-step stride = ny*nz, j-step stride = nz, k-step stride = 1
    movq %rdx, %r10                   # r10 = nz (k stride)
    movq %rsi, %r11
    imulq %rdx, %r11                  # r11 = ny*nz (j stride)
    movq %r11, %r12
    imulq %rdi, %r12                  # r12 = nx*ny*nz = N (i stride = N)

    # Zero out work[0..3N-1] initially? Actually we'll compute r and p separately
    # Work layout: r in work[0..N-1], p in work[N..2N-1], Ap in work[2N..3N-1]
    # We'll use work for r, p, and Ap, plus maybe additional temporaries.

    movq %rbx, %rdi                   # N
    xorl %eax, %eax                   # offset = 0
.Lzero_work:
    vxorpd %ymm0, %ymm0, %ymm0
    # zero work[0..N-1]
    vmovapd %ymm0, (%r14,%rax,8)
    vmovapd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jl .Lzero_work

    # Actually we only need to zero r and p areas; Ap will be computed fresh.
    # So zero work[0..2N-1]
    movq %rbx, %rdi
    xorl %eax, %eax
.Lzero_rp:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    cmpq %rdi, %rax
    jl .Lzero_rp

    # Now compute r = b - A*x, store r in work[0..N-1]
    # We'll compute A*x first into work[2N..3N-1], then subtract from b.
    movq %rbx, %rdi                   # N
    xorl %eax, %eax                   # index i = 0

.Lcompute_Ax:
    # For each point i, compute Ap = 6*x[i] - neighbors
    vmovapd (%r9,%rax,8), %ymm0       # x[i]
    vaddpd %ymm0, %ymm0, %ymm1        # 2*x[i]
    vaddpd %ymm1, %ymm1, %ymm2        # 4*x[i]
    vaddpd %ymm0, %ymm2, %ymm2        # 5*x[i]
    vaddpd %ymm0, %ymm2, %ymm2        # 6*x[i]

    # Subtract neighbors: i-1 (if valid), i+1, i-nz, i+nz, i-ny*nz, i+ny*nz
    # Need to test bounds. We'll check each neighbor in scalar path (slow but correct)
    # For simplicity: loop over all points, tests for each dimension.
    # We'll convert index to (i,j,k) and test boundaries.
    #
    # Since this is assembly, we'll do the neighbor subtraction with checks.
    # But we'll keep it simple: use scalar code for the 7-point stencil.

    # At this point rax is index = i
    # Compute i0 = i % nz, j0 = (i / nz) % ny, k0 = i / (ny*nz)
    xorl %edx, %edx
    movq %rax, %rcx
    divq %r10                        # rax = i/nz (quotient), rdx = i%nz (rem)
    movq %rdx, %r13                  # r13 = iz (k-index mod nz)
    movq %rcx, %rax                  # restore quotient
    # Now rax = i/nz, divide by ny to get j and i-part
    xorl %edx, %edx
    divq %rsi                        # rax = i/(ny*nz), rdx = (i/nz)%ny = j
    movq %rdx, %rbp                  # rbp = j (0-based)
    movq %rax, %rcx                  # rcx = i (0-based)

    # Now we have i_index = rcx, j_index = rbp, k_index = r13

    # Subtract neighbor (i-1) if i>0: offset = -1
    cmpq $0, %rcx
    je .Lskip_im
    vsubpd -8(%r9,%rax,8), %ymm2, %ymm2   # subtract x[i-1]
.Lskip_im:
    # Subtract neighbor (i+1) if i<nx-1
    movq %rcx, %rdx
    incq %rdx
    cmpq %rdi, %rdx                    # rdi = nx
    jge .Lskip_ip
    # offset +1: but offset in linear index is 1 since stride=1 for i? Wait: index = (i*ny+j)*nz+k, so i-step stride = ny*nz, not 1.
    # Actually i is the first dimension, stride = ny*nz.
    vsubpd (%r9,%rax,8), %ymm2, %ymm2   # placeholder, need proper offset.
    # Correction: we need to compute linear index for neighbor (i+1,j,k):
    # that index = ( (i+1)*ny + j )*nz + k = (i*ny + j)*nz + k + ny*nz = current_index + ny*nz
    movq %rax, %rdx
    addq %r11, %rdx                   # r11 = ny*nz
    vsubpd (%r9,%rdx,8), %ymm2, %ymm2
.Lskip_ip:

    # j neighbor: stride = nz
    cmpq $0, %rbp
    je .Lskip_jm
    movq %rax, %rdx
    subq %r10, %rdx
    vsubpd (%r9,%rdx,8), %ymm2, %ymm2
.Lskip_jm:
    movq %rbp, %rdx
    incq %rdx
    cmpq %rsi, %rdx                    # rsi = ny
    jge .Lskip_jp
    movq %rax, %rdx
    addq %r10, %rdx
    vsubpd (%r9,%rdx,8), %ymm2, %ymm2
.Lskip_jp:

    # k neighbor: stride = 1
    cmpq $0, %r13
    je .Lskip_km
    movq %rax, %rdx
    decq %rdx
    vsubpd (%r9,%rdx,8), %ymm2, %ymm2
.Lskip_km:
    movq %r13, %rdx
    incq %rdx
    cmpq %rdx, %rdx                    # rdx = k+1, compare to nz
    cmpq %r10, %rdx
    jge .Lskip_kp
    movq %rax, %rdx
    incq %rdx
    vsubpd (%r9,%rdx,8), %ymm2, %ymm2
.Lskip_kp:

    # Store A*x in work[2N + i]
    movq %rbx, %rdx
    addq %rbx, %rdx                    # 2N
    addq %rax, %rdx
    vmovapd %ymm2, (%r14,%rdx,8)

    # r = b - A*x
    vmovapd (%r8,%rax,8), %ymm0        # b[i]
    vsubpd %ymm2, %ymm0, %ymm0
    vmovapd %ymm0, (%r14,%rax,8)       # store r[i]

    addq $4, %rax
    cmpq %rdi, %rax
    jl .Lcompute_Ax

    # Now we have r in work[0..N-1], A*x in work[2N..3N-1]
    # Initialize p = r, copy r to p (work[N..2N-1])
    xorl %eax, %eax
.Lcopy_r_to_p:
    vmovapd (%r14,%rax,8), %ymm0
    vmovapd %ymm0, (%r14,%rbx,%rax,8)   # p[i] = r[i]
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lcopy_r_to_p

    # Compute r*r (initial) into %xmm0, save
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_r0:
    vmovapd (%r14,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Ldot_r0
    # Reduce ymm0 horizontally to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rsp)              # store rr_old

    # Main iteration loop
    movq %rcx, %r15                    # iters counter
    cmpq $0, %r15
    je .Ldone

.Lloop_iter:
    # Compute Ap = A*p
    # p is in work[N..2N-1], compute A*p into work[2N..3N-1]
    # Same stencil logic as before but applied to p.

    xorl %eax, %eax
.Lcompute_Ap:
    # Load p[i]
    movq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm0      # p[i]
    vaddpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm1, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm2        # 6*p[i]

    # Compute linear index from rax: already the linear index
    # Get i,j,k
    xorl %edx, %edx
    movq %rax, %rcx
    divq %r10
    movq %rdx, %r13
    movq %rcx, %rax
    xorl %edx, %edx
    divq %rsi
    movq %rdx, %rbp
    movq %rax, %rcx

    # Neighbor i-1
    cmpq $0, %rcx
    je .Lskip_im2
    # offset = -ny*nz
    movq %rax, %rdx
    subq %r11, %rdx
    # but we need index of p: work[N+index]
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_im2:
    # i+1
    movq %rcx, %rdx
    incq %rdx
    cmpq %rdi, %rdx
    jge .Lskip_ip2
    movq %rax, %rdx
    addq %r11, %rdx
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_ip2:
    # j-1
    cmpq $0, %rbp
    je .Lskip_jm2
    movq %rax, %rdx
    subq %r10, %rdx
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_jm2:
    # j+1
    movq %rbp, %rdx
    incq %rdx
    cmpq %rsi, %rdx
    jge .Lskip_jp2
    movq %rax, %rdx
    addq %r10, %rdx
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_jp2:
    # k-1
    cmpq $0, %r13
    je .Lskip_km2
    movq %rax, %rdx
    decq %rdx
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_km2:
    # k+1
    movq %r13, %rdx
    incq %rdx
    cmpq %r10, %rdx
    jge .Lskip_kp2
    movq %rax, %rdx
    incq %rdx
    addq %rbx, %rdx
    vsubpd (%r14,%rdx,8), %ymm2, %ymm2
.Lskip_kp2:

    # Store Ap at work[2N+i]
    movq %rbx, %rdx
    addq %rbx, %rdx
    addq %rax, %rdx
    vmovapd %ymm2, (%r14,%rdx,8)

    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lcompute_Ap

    # Compute p·Ap → alpha denominator
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_pAp:
    movq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm1      # p[i]
    movq %rbx, %rdx
    addq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm2      # Ap[i]
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Ldot_pAp
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 16(%rsp)            # p_Ap = alpha denominator

    # load rr_old from 8(%rsp)
    vmovsd 8(%rsp), %xmm0
    vdivsd 16(%rsp), %xmm0, %xmm0     # alpha = rr_old / p_Ap
    vmovsd %xmm0, 24(%rsp)            # store alpha

    # Update x += alpha * p
    vbroadcastsd 24(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_x:
    movq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm0      # p[i]
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd (%r9,%rax,8), %ymm0, %ymm0
    vmovapd %ymm0, (%r9,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lupdate_x

    # r -= alpha * Ap
    xorl %eax, %eax
.Lupdate_r:
    movq %rbx, %rdx
    addq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm0      # Ap[i]
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%r14,%rax,8), %ymm1      # r[i]
    vsubpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%r14,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lupdate_r

    # compute new r·r = rr_new
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_rnew:
    vmovapd (%r14,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Ldot_rnew
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rsp)            # rr_new

    # beta = rr_new / rr_old
    vmovsd 8(%rsp), %xmm0
    vmovsd 32(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, 40(%rsp)            # beta

    # p = r + beta * p
    vbroadcastsd 40(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_p:
    movq %rbx, %rdx
    addq %rax, %rdx
    vmovapd (%r14,%rdx,8), %ymm0      # p[i]
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%r14,%rax,8), %ymm1      # r[i]
    vaddpd %ymm0, %ymm1, %ymm1
    movq %rbx, %rdx
    addq %rax, %rdx
    vmovapd %ymm1, (%r14,%rdx,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Lupdate_p

    # Update rr_old = rr_new
    vmovsd 32(%rsp), %xmm0
    vmovsd %xmm0, 8(%rsp)

    decq %r15
    jnz .Lloop_iter

.Ldone:
    # Return rr_new (which is the final r.r)
    vmovsd 32(%rsp), %xmm0
    # If iters == 0, we didn't run loop → need to compute r.r from initial r
    cmpq $0, %rcx
    jne .Lreturn

    # Compute initial r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_initial:
    vmovapd (%r14,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rbx, %rax
    jl .Ldot_initial
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # return that

.Lreturn:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.section .note.GNU-stack,"",@progbits
