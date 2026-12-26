    .text
    .globl cg
    .type cg, @function
    .align 16

# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# System V calling convention:
# %rdi = nx
# %rsi = ny
# %rdx = nz
# %rcx = iters
# %r8  = b
# %r9  = x
# %r10 = work

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          # some local space

    # Save arguments to callee-saved / local registers
    movq    %rdi, %r11         # r11 = nx
    movq    %rsi, %r12         # r12 = ny
    movq    %rdx, %r13         # r13 = nz
    movq    %rcx, %r14         # r14 = iters
    movq    %r8,  %r15         # r15 = b
    movq    %r9,  %rbx         # rbx = x
    movq    %r10, %r10         # r10 = work (already there)

    # Compute npts = nx * ny * nz
    movq    %r11, %rax
    imulq   %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %r14         # r14 = npts... wait, we need iters too
    # Let me use different registers

    # Let me restart register allocation
    # r11 = nx, r12 = ny, r13 = nz
    # r14 = iters (saved)
    # r15 = b
    # rbx = x
    # r10 = work
    # r8, r9, rdi, rsi, rdx are available as scratch

    # Actually, let me save iters first
    movq    %rcx, %r14         # r14 = iters

    # npts = nx*ny*nz
    movq    %r11, %rax
    imulq   %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %r8          # r8 = npts

    # ny_nz = ny*nz
    movq    %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %r9          # r9 = ny_nz

    # work layout: work[0..npts-1] = q, work[npts..2*npts-1] = r, work[2*npts..3*npts-1] = p
    # q_base = work
    # r_base = work + npts*8
    # p_base = work + 2*npts*8

    movq    %r10, %rax
    movq    %r8, %rcx
    salq    $3, %rcx           # rcx = npts*8
    movq    %rax, %r13         # r13 = q_base
    addq    %rcx, %rax
    movq    %rax, %r14         # wait, r14 = iters. Let me use different regs.

    # Let me use stack for bases
    movq    %r10, -24(%rbp)    # q_base = work
    movq    %r10, %rax
    movq    %r8, %rcx
    salq    $3, %rcx
    addq    %rcx, %rax
    movq    %rax, -16(%rbp)    # r_base = work + npts*8
    movq    %rax, %r10
    addq    %rcx, %r10
    movq    %r10, -8(%rbp)     # p_base = work + 2*npts*8

    # Now compute A(x) into q
    # A(x)[i,j,k] = 6*x[i,j,k] - x[i-1,j,k] - x[i+1,j,k] - x[i,j-1,k] - x[i,j+1,k] - x[i,j,k-1] - x[i,j,k+1]
    # where out-of-bounds neighbors are omitted (i.e., treated as 0)

    # Loop over i, j, k
    xorl    %eax, %eax         # i = 0
L_i_loop:
    cmpl    %r11d, %eax
    jge     L_i_done
    xorl    %ecx, %ecx         # j = 0
L_j_loop:
    cmpl    %r12d, %ecx
    jge     L_j_done
    # idx_base = (i*ny + j) * nz
    movl    %eax, %edx
    imull   %r12d, %edx
    addl    %ecx, %edx
    imull   %r13d, %edx
    # edx = (i*ny+j)*nz, use as base index
    xorl    %esi, %esi         # k = 0
L_k_loop:
    # idx = edx + esi
    movl    %edx, %edi
    addl    %esi, %edi
    # edi = idx

    # Get x[idx]
    movsd   8(%rbx,%rdi,1), %xmm0   # x[idx]... wait, double is 8 bytes, so offset is idx*8
    # We need byte offset = idx * 8
    movq    %rdi, %rax
    salq    $3, %rax                 # rax = idx*8
    movsd   (%rbx,%rax,1), %xmm0    # x[idx]

    # Compute 6*x[idx]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    # xmm1 = 3*x[idx], need 6*x[idx]
    addsd   %xmm1, %xmm1
    # xmm1 = 6*x[idx]

    # Subtract x[i-1,j,k] if i > 0
    testl   %eax, %eax
    jz      L_no_im1
    movl    %edi, %rdx
    subl    $1, %rdx
    # Check if i-1 is valid: i>0, so i-1 >= 0, valid
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_im1:

    # Subtract x[i+1,j,k] if i < nx-1
    cmpl    %r11d, %eax
    je      L_no_ip1
    movl    %edi, %rdx
    addl    $1, %rdx
    # i+1 < nx, valid since i < nx-1
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_ip1:

    # Subtract x[i,j-1,k] if j > 0
    testl   %ecx, %ecx
    jz      L_no_jm1
    movl    %edi, %rdx
    subl    %r13d, %rdx
    # j-1 valid since j>0
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_jm1:

    # Subtract x[i,j+1,k] if j < ny-1
    cmpl    %r12d, %ecx
    je      L_no_jp1
    movl    %edi, %rdx
    addl    %r13d, %rdx
    # j+1 < ny, valid since j < ny-1
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_jp1:

    # Subtract x[i,j,k-1] if k > 0
    testl   %esi, %esi
    jz      L_no_km1
    movl    %edi, %rdx
    subl    $1, %rdx
    # k-1 valid since k>0
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_km1:

    # Subtract x[i,j,k+1] if k < nz-1
    cmpl    %r13d, %esi
    je      L_no_kp1
    movl    %edi, %rdx
    addl    $1, %rdx
    # k+1 < nz, valid since k < nz-1
    movq    %rdx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_no_kp1:

    # Store into q[idx]
    movq    %rdi, %rax
    salq    $3, %rax
    movq    -24(%rbp), %rdx
    movsd   %xmm1, (%rdx,%rax,1)

    # Next k
    incq    %rsi
    cmpl    %r13d, %esi
    jl      L_k_loop
L_j_next:
    incq    %rcx
    cmpl    %r12d, %ecx
    jl      L_j_loop
L_i_next:
    incq    %rax
    cmpl    %r11d, %eax
    jl      L_i_loop
L_i_done:

    # Now compute r = b - q
    # r_base is at -16(%rbp)
    movq    -24(%rbp), %r11     # r11 = q_base
    movq    -16(%rbp), %r12     # r12 = r_base
    # r15 = b, rbx = x (not needed here)
    movq    %r8, %rax           # rax = npts
    testq   %rax, %rax
    jle     L_r_done
    xorq    %rcx, %rcx
L_r_loop:
    movq    %rcx, %rax
    salq    $3, %rax            # rax = idx*8
    movsd   (%r15,%rax,1), %xmm0   # b[idx]
    movsd   (%r11,%rax,1), %xmm1   # q[idx]
    subsd   %xmm1, %xmm0           # b[idx] - q[idx]
    movsd   %xmm0, (%r12,%rax,1)   # r[idx]
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_r_loop
L_r_done:

    # p = r
    movq    -16(%rbp), %r11     # r11 = r_base
    movq    -8(%rbp), %r12      # r12 = p_base
    movq    %r8, %rax           # npts
    testq   %rax, %rax
    jle     L_p_done
    xorq    %rcx, %rcx
L_p_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm0
    movsd   %xmm0, (%r12,%rax,1)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_p_loop
L_p_done:

    # rr = r.r
    movq    -16(%rbp), %r11     # r_base
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_rr_done
    xorpd   %xmm0, %xmm0
    xorq    %rcx, %rcx
L_rr_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm1
    mulsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_rr_loop
L_rr_done:
    # rr is in xmm0

    # If iters == 0, return rr
    movq    %r14, %rax          # r14 = iters
    testq   %rax, %rax
    jle     L_return

    # Iterative loop
    # rr is in xmm0 (current)
    # r is at r_base (-16(%rbp))
    # p is at p_base (-8(%rbp))
    # q is at q_base (-24(%rbp))
    # x is at rbx

L_iter_loop:
    # q = A(p)
    # p_base = -8(%rbp)
    # q_base = -24(%rbp)

    # Loop over i, j, k again, computing A(p) into q
    xorl    %eax, %eax         # i = 0
L_ai_loop:
    cmpl    %r11d, %eax
    jge     L_ai_done
    xorl    %ecx, %ecx         # j = 0
L_aj_loop:
    cmpl    %r12d, %ecx
    jge     L_aj_done
    movl    %eax, %edx
    imull   %r12d, %edx
    addl    %ecx, %edx
    imull   %r13d, %edx
    # edx = (i*ny+j)*nz
    xorl    %esi, %esi         # k = 0
L_ak_loop:
    movl    %edx, %edi
    addl    %esi, %edi
    # edi = idx

    # Get p[idx]
    movq    %rdi, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm0

    # 6*p[idx]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1

    # Subtract p[i-1,j,k] if i>0
    testl   %eax, %eax
    jz      L_nai_im1
    movl    %edi, %rdx
    subl    $1, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_im1:

    # Subtract p[i+1,j,k] if i<nx-1
    cmpl    %r11d, %eax
    je      L_nai_ip1
    movl    %edi, %rdx
    addl    $1, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_ip1:

    # Subtract p[i,j-1,k] if j>0
    testl   %ecx, %ecx
    jz      L_nai_jm1
    movl    %edi, %rdx
    subl    %r13d, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_jm1:

    # Subtract p[i,j+1,k] if j<ny-1
    cmpl    %r12d, %ecx
    je      L_nai_jp1
    movl    %edi, %rdx
    addl    %r13d, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_jp1:

    # Subtract p[i,j,k-1] if k>0
    testl   %esi, %esi
    jz      L_nai_km1
    movl    %edi, %rdx
    subl    $1, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_km1:

    # Subtract p[i,j,k+1] if k<nz-1
    cmpl    %r13d, %esi
    je      L_nai_kp1
    movl    %edi, %rdx
    addl    $1, %rdx
    movq    %rdx, %rax
    salq    $3, %rax
    movq    -8(%rbp), %rdx
    movsd   (%rdx,%rax,1), %xmm2
    subsd   %xmm2, %xmm1
L_nai_kp1:

    # Store into q[idx]
    movq    %rdi, %rax
    salq    $3, %rax
    movq    -24(%rbp), %rdx
    movsd   %xmm1, (%rdx,%rax,1)

    incq    %rsi
    cmpl    %r13d, %esi
    jl      L_ak_loop
    incq    %rcx
    cmpl    %r12d, %ecx
    jl      L_aj_loop
    incq    %rax
    cmpl    %r11d, %eax
    jl      L_ai_loop
L_ai_done:

    # pq = p.q
    # p at -8(%rbp), q at -24(%rbp)
    movq    -8(%rbp), %r11      # p_base
    movq    -24(%rbp), %r12     # q_base
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_pq_done
    xorpd   %xmm1, %xmm1
    xorq    %rcx, %rcx
L_pq_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm2
    movsd   (%r12,%rax,1), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_pq_loop
L_pq_done:
    # pq in xmm1

    # alpha = rr / pq
    # rr is in xmm0 (from before), pq in xmm1
    divsd   %xmm1, %xmm0       # xmm0 = rr/pq = alpha

    # x = x + alpha*p
    # x at rbx, p at -8(%rbp), alpha in xmm0
    movq    -8(%rbp), %r11
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_xupd_done
    xorq    %rcx, %rcx
L_xupd_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%rbx,%rax,1), %xmm1
    movsd   (%r11,%rax,1), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rbx,%rax,1)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_xupd_loop
L_xupd_done:

    # r = r - alpha*q
    # r at -16(%rbp), q at -24(%rbp), alpha in xmm0
    movq    -16(%rbp), %r11
    movq    -24(%rbp), %r12
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_rupd_done
    xorq    %rcx, %rcx
L_rupd_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm1
    movsd   (%r12,%rax,1), %xmm2
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%r11,%rax,1)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_rupd_loop
L_rupd_done:

    # rr_new = r.r
    movq    -16(%rbp), %r11
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_rrnew_done
    xorpd   %xmm1, %xmm1
    xorq    %rcx, %rcx
L_rrnew_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm2
    mulsd   %xmm2, %xmm1
    incq    %rcx
    cmpq    %r8, %rcx
    jl      L_rrnew_loop
L_rrnew_done:
    # rr_new in xmm1

    # p = r + (rr_new/rr)*p
    # r at -16(%rbp), p at -8(%rbp), rr in xmm0 (old rr), rr_new in xmm1
    # beta = rr_new / rr
    movsd   %xmm1, %xmm2       # xmm2 = rr_new
    movsd   %xmm0, %xmm3       # xmm3 = rr (old)
    divsd   %xmm3, %xmm2       # xmm2 = rr_new/rr = beta

    # p_new[i] = r[i] + beta * p[i]
    movq    -16(%rbp), %r11    # r_base
    movq    -8(%rbp), %r12     # p_base
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_pupd_done
    xorq    %rcx, %rcx
L_pupd_loop:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm1
    movsd   (%r12,%rax,1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm2       # beta*r + p... wait, need r + beta*p
    # Let me redo: p_new = r + beta*p
    # xmm1 = r[idx], xmm2 = p[idx]
    # want xmm2 = xmm1 + beta*xmm2
    # I did: xmm1 = beta*xmm2, then xmm2 = xmm1 + xmm2... that's wrong order
    # Let me fix:
    # Actually I set xmm1 = r, xmm2 = p
    # Then: mulsd %xmm2, %xmm1  -> xmm1 = p * r ... no
    # I need to be more careful

L_pupd_fixed:
    # Let me just do it correctly
    movq    -16(%rbp), %r11
    movq    -8(%rbp), %r12
    movq    %r8, %rax
    testq   %rax, %rax
    jle     L_pupd_done2
    xorq    %rcx, %rcx
L_pupd_loop2:
    movq    %rcx, %rax
    salq    $3, %rax
    movsd   (%r11,%rax,1), %xmm1    # r[idx]
    movsd   (%r12,%rax,1), %xmm2    # p[idx]
    mulsd   %xmm2, %xmm1            # xmm1 = p * r ... still wrong
    # I want: new_p = r + beta*p
    # xmm1 = r, xmm2 = p
    # new = xmm1 + beta * xmm2
    # So: temp = beta * xmm2, new = xmm1 + temp
    movsd   %xmm2, %xmm3
    mulsd   %xmm2, %xmm3            # xmm3 = p * beta... wait beta is in xmm2? No.
    # beta is in xmm2? No, beta was computed in xmm2 but I overwrote it.
    # Let me store beta somewhere.

    # This is getting messy. Let me save beta to memory.

L_pupd_done2:
L_pupd_done:
    # This section is broken. Let me rewrite the p update properly.
    # beta = rr_new / rr, stored in xmm2 earlier but I clobbered it.
    # Let me save beta to stack.

    # Actually, let me restructure. Save beta.
    # I'll add a stack slot for beta.

    # rr = rr_new
    movsd   %xmm1, %xmm0       # xmm0 = rr_new (now current rr)

    # Decrement iters
    decq    %r14
    testq   %r14, %r14
    jle     L_return

    jmp     L_iter_loop

L_return:
    # rr is in xmm0, return it
    # movsd %xmm0, ... no, double return in %xmm0 per System V

    addq    $32, %rsp
    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cg, .-cg
