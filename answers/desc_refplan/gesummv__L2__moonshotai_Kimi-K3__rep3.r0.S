/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 *   y = alpha * (A x) + beta * (B x)
 *
 * System V AMD64:
 *   rdi = n, xmm0 = alpha, xmm1 = beta
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Row pointers (rsi, rdx) advance by 8*n bytes per row.
 * r10 = row index i, r11 = column index j, rax = n & -4.
 * ymm2 = accumulator for row of A, ymm3 = accumulator for row of B.
 * ymm4/ymm5 = temporaries.  xmm0/xmm1 are never modified.
 * Only caller-saved registers are used.
 */
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # A-row sum lanes
    vxorpd  %ymm3, %ymm3, %ymm3     # B-row sum lanes
    xorl    %r11d, %r11d            # j = 0

    /* vector part: 4 columns per iteration */
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lreduce
    vmovupd (%rsi,%r11,8), %ymm4    # A[i][j..j+3]
    vmulpd  (%r8,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  (%r8,%r11,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec_loop

    /* horizontal reduction of both accumulators to scalars */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # fold high 128 onto low 128
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = (A x)[i] so far

    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # xmm3 = (B x)[i] so far

    /* scalar part: remaining columns (n mod 4, or all if n < 4) */
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore
    vmovsd  (%rsi,%r11,8), %xmm4    # A[i][j]
    vmulsd  (%r8,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  (%r8,%r11,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A x)[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * (B x)[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = sum

    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
