.section .text
.globl cg

# System V calling convention:
# rdi = nx, rsi = ny, rdx = nz, rcx = iters
# r8 = b, r9 = x, stack args: work

cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %rbx                    # rbx = nx
    movq %rsi, %rbp                    # rbp = ny
    movq %rdx, %r12                    # r12 = nz
    movq %rcx, %r13                    # r13 = iters
    movq %r8, %r14                     # r14 = b
    movq %r9, %r15                     # r15 = x
    movq 64(%rsp), %rax                # load work pointer (after 6 pushes + 64 = 64+48=112, but subq 64 + pushes = 64+48=112)
    movq %rax, 56(%rsp)                # store work pointer

    # Compute total = nx*ny*nz
    movq %rbx, %rax
    imulq %rbp, %rax
    imulq %r12, %rax
    movq %rax, 48(%rsp)                # total points

    # Compute strides
    movq %r12, 40(%rsp)                # nz (k stride = 1)
    movq %rbp, %rax
    imulq %r12, %rax
    movq %rax, 32(%rsp)                # ny*nz (j stride)
    movq %rax, %rcx
    imulq %rbx, %rcx
    movq %rcx, 24(%rsp)                # nx*ny*nz = total (i stride)

    # Compute r = b - A*x, store in work[0..N-1]
    movq 56(%rsp), %rdi                # work pointer
    movq 48(%rsp), %rsi                # total
    xorl %eax, %eax
.Lcompute_r:
    # Handle up to 4 points at a time (but we need scalar for correct boundary checks)
    # For simplicity, process one point at a time
    # Compute linear index for current point
    
    # For point at linear index rax:
    # Compute decomposition into (i,j,k)
    # k = linear index % nz
    # temp = linear index / nz
    # j = temp % ny
    # i = temp / ny
    
    movq %rax, %rcx
    xorl %edx, %edx
    divq %r12                        # rax = quotient, rdx = remainder (k)
    movq %rax, 8(%rsp)               # temp
    movq %rdx, 16(%rsp)              # k
    movq 8(%rsp), %rax
    xorl %edx, %edx
    divq %rbp                        # rax = i, rdx = j
    movq %rax, 0(%rsp)               # i
    movq %rdx, 4(%rsp)               # j (4 bytes, but we only need low 32 bits)
    
    # Load x[i] for this point
    movq %rcx, %rax                  # restore linear index
    movq (%r15,%rax,8), %xmm0        # x[linear]
    
    # Compute 6*x
    movapd %xmm0, %xmm1
    addpd %xmm1, %xmm1               # 2*x
    movapd %xmm1, %xmm2
    addpd %xmm2, %xmm2               # 4*x
    addpd %xmm0, %xmm2               # 5*x
    addpd %xmm0, %xmm2               # 6*x
    
    # Subtract neighbors: i-1, i+1 (stride = total), j-1, j+1 (stride = ny*nz), k-1, k+1 (stride = 1)
    # Check i bounds
    movq 0(%rsp), %rdx               # i
    testq %rdx, %rdx
    jz .Lskip_im
    # i-1: subtract x[linear - total]
    movq %rax, %rcx
    subq 24(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_im:
    movq 0(%rsp), %rdx               # i
    incq %rdx
    cmpq %rbx, %rdx
    jge .Lskip_ip
    # i+1: subtract x[linear + total]
    movq %rax, %rcx
    addq 24(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_ip:
    # Check j bounds
    movq 4(%rsp), %rdx               # j
    testq %rdx, %rdx
    jz .Lskip_jm
    # j-1: subtract x[linear - ny*nz]
    movq %rax, %rcx
    subq 32(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jm:
    movq 4(%rsp), %rdx               # j
    incq %rdx
    cmpq %rbp, %rdx
    jge .Lskip_jp
    # j+1: subtract x[linear + ny*nz]
    movq %rax, %rcx
    addq 32(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jp:
    # Check k bounds
    movq 16(%rsp), %rdx              # k
    testq %rdx, %rdx
    jz .Lskip_km
    # k-1: subtract x[linear - 1]
    movq %rax, %rcx
    decq %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_km:
    movq 16(%rsp), %rdx              # k
    incq %rdx
    cmpq %r12, %rdx
    jge .Lskip_kp
    # k+1: subtract x[linear + 1]
    movq %rax, %rcx
    incq %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_kp:
    
    # Store A*x result temporarily (we'll just compute r = b - A*x now)
    # r[linear] = b[linear] - (6*x - neighbors)
    movsd (%r14,%rax,8), %xmm0       # b[linear]
    subsd %xmm2, %xmm0               # b - A*x
    movsd %xmm0, (%rdi,%rax,8)       # work[linear] = r
    
    incq %rax
    cmpq %rsi, %rax
    jl .Lcompute_r
    
    # Copy r to p (work[N..2N-1])
    movq 56(%rsp), %rdi              # work
    movq 48(%rsp), %rsi              # total
    xorl %eax, %eax
.Lcopy_rp:
    movsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,%rax,8)  # work[total + linear] = r[linear]
    incq %rax
    cmpq %rsi, %rax
    jl .Lcopy_rp
    
    # Compute initial r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_r0:
    vmovapd (%rdi,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_r0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rsp)            # rr_old
    
    # If iters == 0, return rr_old
    cmpq $0, %r13
    je .Ldone
    
    # Main iteration loop
    movq %r13, %rcx                  # iteration counter
.Lloop:
    # Compute Ap = A*p, store in work[2N..3N-1]
    movq 56(%rsp), %rdi
    movq 48(%rsp), %rsi              # total
    
    xorl %eax, %eax
.Lcompute_ap:
    # Compute linear index for current point
    movq %rax, %rcx
    xorl %edx, %edx
    divq %r12
    movq %rax, 8(%rsp)               # temp
    movq %rdx, 16(%rsp)              # k
    movq 8(%rsp), %rax
    xorl %edx, %edx
    divq %rbp
    movq %rax, 0(%rsp)               # i
    movq %rdx, 4(%rsp)               # j
    
    # Load p[linear] = work[total + linear]
    movq %rcx, %rax                  # linear index
    movq %rsi, %rdx
    addq %rax, %rdx
    movsd (%rdi,%rdx,8), %xmm0       # p[linear]
    
    # Compute 6*p
    movapd %xmm0, %xmm1
    addpd %xmm1, %xmm1               # 2*p
    movapd %xmm1, %xmm2
    addpd %xmm2, %xmm2               # 4*p
    addpd %xmm0, %xmm2               # 5*p
    addpd %xmm0, %xmm2               # 6*p
    
    # Subtract neighbors
    movq 0(%rsp), %rdx               # i
    testq %rdx, %rdx
    jz .Lskip_im2
    movq %rax, %rcx
    subq 24(%rsp), %rcx
    addq %rsi, %rcx                  # offset into p area
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_im2:
    movq 0(%rsp), %rdx
    incq %rdx
    cmpq %rbx, %rdx
    jge .Lskip_ip2
    movq %rax, %rcx
    addq 24(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_ip2:
    movq 4(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lskip_jm2
    movq %rax, %rcx
    subq 32(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jm2:
    movq 4(%rsp), %rdx
    incq %rdx
    cmpq %rbp, %rdx
    jge .Lskip_jp2
    movq %rax, %rcx
    addq 32(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jp2:
    movq 16(%rsp), %rdx              # k
    testq %rdx, %rdx
    jz .Lskip_km2
    movq %rax, %rcx
    decq %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_km2:
    movq 16(%rsp), %rdx
    incq %rdx
    cmpq %r12, %rdx
    jge .Lskip_kp2
    movq %rax, %rcx
    incq %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_kp2:
    
    # Store Ap = 6*p - neighbors at work[2N + linear]
    movq %rsi, %rdx
    addq %rsi, %rdx                  # 2N
    addq %rax, %rdx
    movsd %xmm2, (%rdi,%rdx,8)
    
    incq %rax
    cmpq %rsi, %rax
    jl .Lcompute_ap
    
    # Compute p·Ap
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_pAp:
    movq %rsi, %rdx
    addq %rax, %rdx                  # p[linear] index = total + linear
    vmovapd (%rdi,%rdx,8), %ymm1
    movq %rsi, %rdx
    addq %rsi, %rdx
    addq %rax, %rdx                  # Ap[linear] index = 2*total + linear
    vmovapd (%rdi,%rdx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_pAp
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 16(%rsp)           # p_Ap
    
    # alpha = rr_old / p_Ap
    vmovsd 8(%rsp), %xmm0
    vdivsd 16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 24(%rsp)           # alpha
    
    # x += alpha * p
    vbroadcastsd 24(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_x:
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0     # p[linear]
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd (%r15,%rax,8), %ymm0, %ymm0
    vmovapd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_x
    
    # r -= alpha * Ap
    xorl %eax, %eax
.Lupdate_r:
    movq %rsi, %rdx
    addq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0     # Ap[linear]
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%rdi,%rax,8), %ymm1     # r[linear]
    vsubpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rdi,%rax,8)
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_r
    
    # Compute new r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_rnew:
    vmovapd (%rdi,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_rnew
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rsp)           # rr_new
    
    # beta = rr_new / rr_old
    vmovsd 8(%rsp), %xmm0
    vmovsd 32(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, 40(%rsp)           # beta
    
    # p = r + beta * p
    vbroadcastsd 40(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_p:
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0     # p[linear]
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%rdi,%rax,8), %ymm1     # r[linear]
    vaddpd %ymm0, %ymm1, %ymm1
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd %ymm1, (%rdi,%rdx,8)     # p[linear] = r + beta*p
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_p
    
    # Update rr_old = rr_new
    vmovsd 32(%rsp), %xmm0
    vmovsd %xmm0, 8(%rsp)
    
    decq %r13
    jnz .Lloop
    
.Ldone:
    # Return rr_old (which is final r.r)
    vmovsd 8(%rsp), %xmm0
    
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.section .note.GNU-stack,"",@progbits
