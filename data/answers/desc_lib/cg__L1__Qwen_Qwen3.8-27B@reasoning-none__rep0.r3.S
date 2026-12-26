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
    subq    $48, %rsp          # local space: -8, -16, -24 for bases; -32, -40, -48 for nx,ny,nz (64-bit)
                                # Actually let's use -32, -40, -48 for nx, ny, nz as 64-bit

    # Save arguments
    movq    %rdi, -32(%rbp)    # nx
    movq    %rsi, -40(%rbp)    # ny
    movq    %rdx, -48(%rbp)    # nz
    movq    %rcx, %r11         # r11 = iters
    movq    %r8,  %r12         # r12 = b
    movq    %r9,  %r13         # r13 = x
    movq    %r10, %r14         # r14 = work

    # Compute npts = nx * ny * nz
    movq    -32(%rbp), %rax    # nx
    imulq   -40(%rbp), %rax    # rax = nx * ny
    imulq   -48(%rbp), %rax    # rax = nx * ny * nz = npts
    movq    %rax, %r15         # r15 = npts

    # Set up work array bases:
    # work[0 .. npts-1]       = q
    # work[npts .. 2*npts-1]  = r
    # work[2*npts .. 3*npts-1]= p
    movq    %r14, -24(%rbp)    # q_base = work
    movq    %r14, %rax
    movq    %r15, %rcx
    salq    $3, %rcx           # rcx = npts * 8
    addq    %rcx, %rax
    movq    %rax, -16(%rbp)    # r_base = work + npts*8
    addq    %rcx, %rax
    movq    %rax, -8(%rbp)     # p_base = work + 2*npts*8

    # ============================================================
    # Compute A(x) into q
    # A(x)[i,j,k] = 6*x[i,j,k] - neighbors (omit out-of-bounds)
    # ============================================================
    # We'll loop i from 0 to nx-1, j from 0 to ny-1, k from 0 to nz-1
    # Use 64-bit indices for safety with large grids

    movq    $0, %rax           # i = 0
L_ai_outer:
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    jge     L_ai_end
    movq    $0, %r8            # j = 0
L_aj_outer:
    movq    -40(%rbp), %rcx
    cmpq    %rcx, %r8
    jge     L_aj_end
    # base_idx = (i * ny + j) * nz
    movq    %rax, %r9
    movq    -40(%rbp), %rcx
    imulq   %rcx, %r9          # r9 = i * ny
    addq    %r8, %r9           # r9 = i * ny + j
    movq    -48(%rbp), %rcx
    imulq   %rcx, %r9          # r9 = (i*ny+j) * nz = base_idx

    movq    $0, %r10           # k = 0
L_ak_inner:
    movq    -48(%rbp), %rcx
    cmpq    %rcx, %r10
    jge     L_ak_end

    # idx = base_idx + k
    movq    %r9, %r11
    addq    %r10, %r11         # r11 = idx

    # byte_offset = idx * 8
    salq    $3, %r11           # r11 = idx * 8

    # Load x[idx]
    movsd   (%r13, %r11), %xmm0

    # Compute 6 * x[idx]
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1       # xmm1 = 6*x[idx]

    # Subtract x[i-1,j,k] if i > 0
    testq   %rax, %rax
    jz      L_skip_im1
    # idx_im1 = idx - 1
    movq    %r11, %r10
    subq    $8, %r10           # byte offset
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_im1:

    # Subtract x[i+1,j,k] if i < nx-1
    movq    -32(%rbp), %r10
    decq    %r10               # nx-1
    cmpq    %rax, %r10
    je      L_skip_ip1
    # idx_ip1 = idx + 1
    movq    %r11, %r10
    addq    $8, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_ip1:

    # Subtract x[i,j-1,k] if j > 0
    testq   %r8, %r8
    jz      L_skip_jm1
    # idx_jm1 = idx - nz
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    subq    %rcx, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_jm1:

    # Subtract x[i,j+1,k] if j < ny-1
    movq    -40(%rbp), %r10
    decq    %r10
    cmpq    %r8, %r10
    je      L_skip_jp1
    # idx_jp1 = idx + nz
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    addq    %rcx, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_jp1:

    # Subtract x[i,j,k-1] if k > 0
    testq   %r10, %r10         # wait, r10 was clobbered. Let me use a different approach
    # Actually, let me reload k into a register for the check
    # Let me use %r10 for the index offset and %rax for i, %r8 for j, and a separate variable for k
    # Let me redo the k loop with a cleaner approach

    # I'll restructure: use %rax=i, %r8=j, %r9=base_idx, and loop k with %r10
    # But I need k for the bounds check. Let me store k properly.

    # Let me restart the inner k loop more carefully.
    # I'll use:
    #   %rax = i
    #   %r8  = j
    #   %r9  = base_idx (in elements, not bytes)
    #   %r10 = k (current)
    #   %r11 = idx in bytes for current (i,j,k)

    # For k bounds:
    #   if k > 0: subtract x[i,j,k-1]
    #   if k < nz-1: subtract x[i,j,k+1]

    # Let me redo from L_ak_inner with cleaner register usage.

L_ak_inner_fixed:
    # %rax = i, %r8 = j, %r9 = base_idx (elements), %r10 = k
    movq    %r9, %r11
    addq    %r10, %r11         # r11 = idx (elements)
    salq    $3, %r11           # r11 = byte offset

    movsd   (%r13, %r11), %xmm0

    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1

    # i-1
    testq   %rax, %rax
    jz      L_skip_im1_f
    movq    %r11, %r10
    subq    $8, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_im1_f:

    # i+1
    movq    -32(%rbp), %r10
    decq    %r10
    cmpq    %rax, %r10
    je      L_skip_ip1_f
    movq    %r11, %r10
    addq    $8, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_ip1_f:

    # j-1
    testq   %r8, %r8
    jz      L_skip_jm1_f
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    subq    %rcx, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_jm1_f:

    # j+1
    movq    -40(%rbp), %r10
    decq    %r10
    cmpq    %r8, %r10
    je      L_skip_jp1_f
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    addq    %rcx, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_jp1_f:

    # k-1
    testq   %r10, %r10
    jz      L_skip_km1_f
    movq    %r11, %r10
    subq    $8, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_km1_f:

    # k+1
    movq    -48(%rbp), %r10
    decq    %r10
    cmpq    %r10, %r10
    # wait, I need to compare current k with nz-1
    # r10 currently holds k. Let me save it.
    movq    %r10, %rcx       # save k
    movq    -48(%rbp), %r10
    decq    %r10             # nz-1
    cmpq    %rcx, %r10
    je      L_skip_kp1_f
    movq    %r11, %r10
    addq    $8, %r10
    movsd   (%r13, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_skip_kp1_f:

    # Store to q
    movq    -24(%rbp), %r10
    movsd   %xmm1, (%r10, %r11)

    # Next k
    incq    %r10
    movq    -48(%rbp), %rcx
    cmpq    %rcx, %r10
    jl      L_ak_inner_fixed

L_ak_end:
    incq    %r8
    movq    -40(%rbp), %rcx
    cmpq    %rcx, %r8
    jl      L_aj_outer

L_aj_end:
    incq    %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    jl      L_ai_outer

L_ai_end:

    # ============================================================
    # r = b - q
    # ============================================================
    movq    -24(%rbp), %rax    # q_base
    movq    -16(%rbp), %rcx    # r_base
    movq    $0, %r8            # index
L_r_loop:
    cmpq    %r15, %r8
    jge     L_r_done
    leaq    (%r8, %r8, 7), %r9   # r9 = idx * 8
    movsd   (%r12, %r9), %xmm0   # b[idx]
    movsd   (%rax, %r9), %xmm1   # q[idx]
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx, %r9)   # r[idx]
    incq    %r8
    jmp     L_r_loop
L_r_done:

    # ============================================================
    # p = r
    # ============================================================
    movq    -16(%rbp), %rax    # r_base
    movq    -8(%rbp), %rcx     # p_base
    movq    $0, %r8
L_p_loop:
    cmpq    %r15, %r8
    jge     L_p_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm0
    movsd   %xmm0, (%rcx, %r9)
    incq    %r8
    jmp     L_p_loop
L_p_done:

    # ============================================================
    # rr = r · r
    # ============================================================
    movq    -16(%rbp), %rax
    xorpd   %xmm0, %xmm0
    movq    $0, %r8
L_rr_loop:
    cmpq    %r15, %r8
    jge     L_rr_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm1
    mulsd   %xmm1, %xmm0
    incq    %r8
    jmp     L_rr_loop
L_rr_done:
    # rr in xmm0

    # ============================================================
    # Main iteration loop
    # ============================================================
    testq   %r11, %r11         # iters
    jle     L_return

L_iter_loop:
    # q = A(p)
    # Same as computing A(x) but with p instead of x, storing to q
    movq    $0, %rax           # i = 0
L_ai2_outer:
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    jge     L_ai2_end
    movq    $0, %r8            # j = 0
L_aj2_outer:
    movq    -40(%rbp), %rcx
    cmpq    %rcx, %r8
    jge     L_aj2_end
    movq    %rax, %r9
    movq    -40(%rbp), %rcx
    imulq   %rcx, %r9
    addq    %r8, %r9
    movq    -48(%rbp), %rcx
    imulq   %rcx, %r9          # base_idx

    movq    $0, %r10           # k = 0
L_ak2_inner:
    movq    -48(%rbp), %rcx
    cmpq    %rcx, %r10
    jge     L_ak2_end

    movq    %r9, %r11
    addq    %r10, %r11
    salq    $3, %r11

    movq    -8(%rbp), %r12     # p_base
    movsd   (%r12, %r11), %xmm0

    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm1

    # i-1
    testq   %rax, %rax
    jz      L_s2_im1
    movq    %r11, %r10
    subq    $8, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_im1:

    # i+1
    movq    -32(%rbp), %r10
    decq    %r10
    cmpq    %rax, %r10
    je      L_s2_ip1
    movq    %r11, %r10
    addq    $8, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_ip1:

    # j-1
    testq   %r8, %r8
    jz      L_s2_jm1
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    subq    %rcx, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_jm1:

    # j+1
    movq    -40(%rbp), %r10
    decq    %r10
    cmpq    %r8, %r10
    je      L_s2_jp1
    movq    %r11, %r10
    movq    -48(%rbp), %rcx
    salq    $3, %rcx
    addq    %rcx, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_jp1:

    # k-1
    testq   %r10, %r10
    jz      L_s2_km1
    movq    %r11, %r10
    subq    $8, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_km1:

    # k+1
    movq    %r10, %rcx
    movq    -48(%rbp), %r10
    decq    %r10
    cmpq    %rcx, %r10
    je      L_s2_kp1
    movq    %r11, %r10
    addq    $8, %r10
    movsd   (%r12, %r10), %xmm2
    subsd   %xmm2, %xmm1
L_s2_kp1:

    # Store to q
    movq    -24(%rbp), %r10
    movsd   %xmm1, (%r10, %r11)

    incq    %r10
    movq    -48(%rbp), %rcx
    cmpq    %rcx, %r10
    jl      L_ak2_inner

L_ak2_end:
    incq    %r8
    movq    -40(%rbp), %rcx
    cmpq    %rcx, %r8
    jl      L_aj2_outer

L_aj2_end:
    incq    %rax
    movq    -32(%rbp), %rcx
    cmpq    %rcx, %rax
    jl      L_ai2_outer

L_ai2_end:

    # pq = p · q
    movq    -8(%rbp), %rax     # p_base
    movq    -24(%rbp), %rcx    # q_base
    xorpd   %xmm1, %xmm1
    movq    $0, %r8
L_pq_loop:
    cmpq    %r15, %r8
    jge     L_pq_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm2
    movsd   (%rcx, %r9), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r8
    jmp     L_pq_loop
L_pq_done:
    # pq in xmm1

    # alpha = rr / pq
    divsd   %xmm1, %xmm0       # xmm0 = alpha

    # x = x + alpha * p
    movq    -8(%rbp), %rax     # p_base
    movq    $0, %r8
L_xupd_loop:
    cmpq    %r15, %r8
    jge     L_xupd_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%r13, %r9), %xmm1    # x[idx]
    movsd   (%rax, %r9), %xmm2    # p[idx]
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r13, %r9)
    incq    %r8
    jmp     L_xupd_loop
L_xupd_done:

    # r = r - alpha * q
    movq    -16(%rbp), %rax    # r_base
    movq    -24(%rbp), %rcx    # q_base
    movq    $0, %r8
L_rupd_loop:
    cmpq    %r15, %r8
    jge     L_rupd_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm1    # r[idx]
    movsd   (%rcx, %r9), %xmm2    # q[idx]
    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax, %r9)
    incq    %r8
    jmp     L_rupd_loop
L_rupd_done:

    # rr_new = r · r
    movq    -16(%rbp), %rax
    xorpd   %xmm1, %xmm1
    movq    $0, %r8
L_rrnew_loop:
    cmpq    %r15, %r8
    jge     L_rrnew_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm2
    mulsd   %xmm2, %xmm1
    incq    %r8
    jmp     L_rrnew_loop
L_rrnew_done:
    # rr_new in xmm1

    # beta = rr_new / rr
    # Save old rr (in xmm0) and compute beta
    movsd   %xmm1, %xmm2       # xmm2 = rr_new
    divsd   %xmm0, %xmm2       # xmm2 = rr_new / rr = beta

    # p = r + beta * p
    # Store beta to stack
    movsd   %xmm2, -40(%rbp)

    movq    -16(%rbp), %rax    # r_base
    movq    -8(%rbp), %rcx     # p_base
    movq    $0, %r8
L_pupd_loop:
    cmpq    %r15, %r8
    jge     L_pupd_done
    leaq    (%r8, %r8, 7), %r9
    movsd   (%rax, %r9), %xmm1    # r[idx]
    movsd   (%rcx, %r9), %xmm2    # p[idx]
    movsd   -40(%rbp), %xmm3      # beta
    mulsd   %xmm3, %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx, %r9)    # p_new[idx]
    incq    %r8
    jmp     L_pupd_loop
L_pupd_done:

    # rr = rr_new
    movsd   %xmm1, %xmm0

    # Decrement iters
    decq    %r11
    testq   %r11, %r11
    jle     L_return

    jmp     L_iter_loop

L_return:
    # xmm0 holds rr, return in xmm0
    addq    $48, %rsp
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
