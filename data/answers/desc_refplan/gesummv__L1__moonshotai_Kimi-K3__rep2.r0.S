    .text
    .globl  gesummv
    .type   gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta,
 * rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 */
gesummv:
    movq    %rdi, %rax          /* rax = n & -4 (vector column limit) */
    andq    $-4, %rax

    xorl    %r10d, %r10d        /* i = 0 */

.Lrow:
    /* per-row accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2 /* sum of A[i][j]*x[j] */
    vxorpd  %ymm3, %ymm3, %ymm3 /* sum of B[i][j]*x[j] */

    xorl    %r11d, %r11d        /* j = 0 */

    /* vector loop: 4 columns per iteration */
    cmpq    %rax, %r11
    jae     .Lreduce_start
.Lvec:
    vmovupd (%r8,%r11,8), %ymm4         /* x[j..j+3] */
    vmovupd (%rsi,%r11,8), %ymm5        /* A[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5        /* B[i][j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec

.Lreduce_start:
    /* horizontal sum of ymm2 -> low lane of xmm2 */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    /* horizontal sum of ymm3 -> low lane of xmm3 */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    /* scalar loop: remaining columns (n not a multiple of 4, or n < 4) */
    cmpq    %rdi, %r11
    jae     .Lstore
.Lscal:
    vmovsd  (%r8,%r11,8), %xmm4         /* x[j] */
    vmovsd  (%rsi,%r11,8), %xmm5        /* A[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5        /* B[i][j] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscal

.Lstore:
    /* tmp[i] = A-sum */
    vmovsd  %xmm2, (%rcx,%r10,8)

    /* y[i] = alpha * tmp[i] + beta * B-sum */
    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * A-sum */
    vmulsd  %xmm1, %xmm3, %xmm3         /* beta  * B-sum */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    /* advance row pointers by one row (8*n bytes) */
    leaq    (%rsi,%rdi,8), %rsi
    leaq    (%rdx,%rdi,8), %rdx

    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
