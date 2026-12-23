/* mvt: x1 += A * y_1 ; x2 += A^T * y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * The two matrix-vector products are fused into a single pass over A:
 * for each row i:
 *     for j: x1[i] += A[i][j]*y_1[j]
 *            x2[j] += A[i][j]*y_2[i]
 * This touches every element of A exactly once (row-major, streaming).
 *
 * AVX (256-bit) only, no FMA, no AVX-512.
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10              /* n */
    testq   %r10, %r10
    jle     .Ldone

    movq    %r10, %r14
    andq    $-8, %r14               /* n8 = n & ~7  : limit of 8-wide loop  */
    movq    %r10, %r15
    andq    $-4, %r15               /* n4 = n & ~3  : limit of 4-wide step  */
    leaq    0(,%r10,8), %rbx        /* row stride of A in bytes = 8*n       */
    xorl    %r11d, %r11d            /* i = 0 */

/* ------------------------------------------------------------------ */
.Louter:
    vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 = 0 (full ymm cleared)    */
    vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 = 0                       */
    vbroadcastsd (%r8,%r11,8), %ymm2 /* ymm2 = y_2[i] x4              */
    xorl    %r12d, %r12d            /* j = 0 */

    cmpq    %r14, %r12
    jge     .Lafter8

    .p2align 4
.Lloop8:
    vmovupd (%r9,%r12,8), %ymm3             /* A[i][j   .. j+3] */
    vmovupd 32(%r9,%r12,8), %ymm4           /* A[i][j+4 .. j+7] */

    /* ---- x1[i] partial dot product with y_1 ---- */
    vmulpd  (%rcx,%r12,8), %ymm3, %ymm5
    vmulpd  32(%rcx,%r12,8), %ymm4, %ymm6
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1

    /* ---- x2[j..] += A[i][j..] * y_2[i] ---- */
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%rdx,%r12,8), %ymm3, %ymm3
    vaddpd  32(%rdx,%r12,8), %ymm4, %ymm4
    vmovupd %ymm3, (%rdx,%r12,8)
    vmovupd %ymm4, 32(%rdx,%r12,8)

    addq    $8, %r12
    cmpq    %r14, %r12
    jl      .Lloop8

.Lafter8:
    /* one optional 4-wide step */
    cmpq    %r15, %r12
    jge     .Lafter4
    vmovupd (%r9,%r12,8), %ymm3
    vmulpd  (%rcx,%r12,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rdx,%r12,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r12,8)
    addq    $4, %r12

.Lafter4:
    /* horizontal reduction of the two vector accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0             /* xmm0 = scalar dot sum */

    cmpq    %r10, %r12
    jge     .Lstore

    /* scalar remainder (n mod 4 elements) */
.Lloop1:
    vmovsd  (%r9,%r12,8), %xmm3             /* A[i][j] */
    vmulsd  (%rcx,%r12,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rdx,%r12,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r12,8)
    addq    $1, %r12
    cmpq    %r10, %r12
    jl      .Lloop1

.Lstore:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0     /* x1[i] += dot */
    vmovsd  %xmm0, (%rsi,%r11,8)

    addq    %rbx, %r9                       /* next row of A */
    incq    %r11
    cmpq    %r10, %r11
    jl      .Louter

/* ------------------------------------------------------------------ */
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
