/* call-id: 823019 */
/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1 += A  * y_1
 *   x2 += A^T * y_2
 *
 * A is n x n, row-major:  A(i,j) = A[i*n + j].
 *
 * System V arguments:
 *   rdi = n,  rsi = x1,  rdx = x2,  rcx = y_1,  r8 = y_2,  r9 = A
 *
 * Only caller-saved registers are used.
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n & -4 (largest multiple of 4 <= n) */
    xorl    %r10d, %r10d            /* r10 = i = 0 */
                                    /* r9  = &A[0][0], advances one row per i */

    .p2align 4
.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2     /* ymm2 = 0: accumulates row i . y_1 */
    vbroadcastsd (%r8,%r10,8), %ymm3 /* ymm3 = y_2[i] in all four lanes */
    xorl    %r11d, %r11d            /* r11 = j = 0 */

/* ---- vector part: four columns per iteration ---- */
.Lcol_vec:
    cmpq    %rax, %r11
    jae     .Lreduce                /* while (j < n&-4) */
    vmovupd (%r9,%r11,8), %ymm4     /* ymm4 = A[i][j..j+3] */
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5   /* A[i][j..j+3] * y_1[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2     /* dot product accumulator */
    vmulpd  %ymm3, %ymm4, %ymm5     /* A[i][j..j+3] * y_2[i] */
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5   /* + x2[j..j+3] */
    vmovupd %ymm5, (%rdx,%r11,8)    /* store x2[j..j+3] */
    addq    $4, %r11
    jmp     .Lcol_vec

/* ---- horizontal reduction of ymm2 to a scalar in xmm2 ---- */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     /* low128 += high128 */
    vunpckhpd %xmm2, %xmm2, %xmm4   /* xmm4[0] = xmm2[1] */
    vaddsd  %xmm4, %xmm2, %xmm2     /* xmm2[0] = full partial sum */

/* ---- scalar part: remaining columns (j < n) ---- */
.Lcol_scalar:
    cmpq    %rdi, %r11
    jae     .Lrow_done              /* while (j < n) */
    vmovsd  (%r9,%r11,8), %xmm4     /* xmm4 = A[i][j] */
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   /* A[i][j] * y_1[j] */
    vaddsd  %xmm5, %xmm2, %xmm2     /* dot product accumulator */
    vmulsd  %xmm3, %xmm4, %xmm5     /* A[i][j] * y_2[i] */
    vaddsd  (%rdx,%r11,8), %xmm5, %xmm5   /* + x2[j] */
    vmovsd  %xmm5, (%rdx,%r11,8)    /* store x2[j] */
    incq    %r11
    jmp     .Lcol_scalar

/* ---- finish row i ---- */
.Lrow_done:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2   /* x1[i] + dot(row i, y_1) */
    vmovsd  %xmm2, (%rsi,%r10,8)
    leaq    (%r9,%rdi,8), %r9       /* advance A row pointer by n doubles */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow_loop              /* while (i < n) */

    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
