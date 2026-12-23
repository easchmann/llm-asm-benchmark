    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta
# %rcx=C, %r8=A, %r9=B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save scalars
    vmovsd  %xmm0, %xmm4      # alpha
    vmovsd  %xmm1, %xmm5      # beta

    # Save dimensions
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk

    xorl    %eax, %eax        # i = 0

.Li_loop:
    # C_row = C + i * nj * 8
    movq    %rax, %r11
    imulq   %r13, %r11
    lea     (%rcx,%r11,8), %rbx      # rbx = &C[i][0]

    # A_row = A + i * nk * 8
    movq    %rax, %r11
    imulq   %r14, %r11
    lea     (%r8,%r11,8), %r11       # r11 = &A[i][0]

    # ---- Scale C row by beta ----
    movq    %r13, %r10
    shrq    $2, %r10              # vec_iters = nj/4
    movq    %r13, %r15
    andq    $3, %r15              # rem = nj%4

    testq   %r10, %r10
    je      .Lscale_tail

.Lscale_vec:
    vmovupd (%rbx), %ymm0
    vbroadcastsd %xmm5, %ymm1
    vmulpd  %ymm0, %ymm1
    vmovupd %ymm1, (%rbx)
    addq    $32, %rbx
    decq    %r10
    jnz     .Lscale_vec

    jmp     .Lscale_done

.Lscale_tail:
    testq   %r15, %r15
    je      .Lscale_done

.Lscale_tail_loop:
    vmovsd  (%rbx), %xmm0
    vmulpd  %xmm5, %xmm0
    vmovsd  %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %r15
    jnz     .Lscale_tail_loop

.Lscale_done:
    # Reset C_row pointer
    movq    %rax, %r10
    imulq   %r13, %r10
    lea     (%rcx,%r10,8), %rbx      # rbx = &C[i][0] again

    # ---- k loop ----
    xorl    %ecx, %ecx              # k = 0

    testq   %r14, %r14
    je      .Lnext_i

.Lk_loop:
    # val = alpha * A[i][k]
    vmovsd  (%r11,%rcx,8), %xmm2
    vmulpd  %xmm4, %xmm2            # xmm2 = val

    # B_row = B + k * nj * 8
    movq    %rcx, %r10
    imulq   %r13, %r10
    lea     (%r9,%r10,8), %r10      # r10 = &B[k][0]

    # j loop vectorized
    movq    %r13, %r11
    shrq    $2, %r11              # vec_iters
    movq    %r13, %r15
    andq    $3, %r15              # rem

    # Save C_row in a register we can reuse; use r12 temporarily? No.
    # Let me save C_row to a local on stack or just recompute after.
    # I'll advance rbx and recompute after the j loop.

    testq   %r11, %r11
    je      .Lcomp_tail

.Lcomp_vec:
    vmovupd (%rbx), %ymm0
    vmovupd (%r10), %ymm1
    vbroadcastsd %xmm2, %ymm3
    vmulpd  %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0
    vmovupd %ymm0, (%rbx)
    addq    $32, %rbx
    addq    $32, %r10
    decq    %r11
    jnz     .Lcomp_vec

    jmp     .Lcomp_done

.Lcomp_tail:
    testq   %r15, %r15
    je      .Lcomp_done

.Lcomp_tail_loop:
    vmovsd  (%r10), %xmm0
    vmulpd  %xmm2, %xmm0
    vaddsd  %xmm0, (%rbx)
    addq    $8, %rbx
    addq    $8, %r10
    decq    %r15
    jnz     .Lcomp_tail_loop

.Lcomp_done:
    # Recompute C_row base (rbx was advanced)
    movq    %rax, %r10
    imulq   %r13, %r10
    lea     (%rcx,%r10,8), %rbx

    incl    %ecx
    cmpq    %r14, %rcx
    jl      .Lk_loop

.Lnext_i:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Li_loop

    addq    $0, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
