/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower-triangular matrix-vector product.
 *   L : n x n, row-major, element (i,j) at L[i*n + j], only j <= i used
 *   x : input vector, n doubles
 *   y : output vector, n doubles
 *
 * Algorithm, per row i:  y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 * The dot product is evaluated with 256-bit AVX (4 doubles) accumulators
 * plus a small scalar tail; the very last vector lanes are combined
 * horizontally at the end of every row.
 *
 * System V AMD64 ABI:  n=%rdi, L=%rsi, x=%rdx, y=%rcx
 * Non-VEX (SSE) instructions are deliberately avoided so that no AVX/SSE
 * transition penalties occur; vzeroupper is issued before returning so the
 * caller can use SSE freely.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        testq   %rdi, %rdi              /* n <= 0 ? (n >= 1 in practice) */
        jle     .Ldone

        xorq    %r8, %r8                /* i = 0 */

        .p2align 4
.Lrow:
        leaq    1(%r8), %r10            /* len = i + 1  (row length) */
        movq    %rsi, %rax              /* row pointer into L */
        movq    %rdx, %r11              /* x pointer */

        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator A */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator B */
        vxorpd  %ymm7, %ymm7, %ymm7     /* scalar tail accumulator */

        movq    %r10, %r9               /* remaining elements */
        cmpq    $8, %r9
        jb      .Lscalar                /* short row: scalar only */

        .p2align 4
.Lvec:
        vmovupd (%rax), %ymm2           /* L[i*n + j .. j+3] */
        vmovupd 32(%rax), %ymm3         /* L[i*n + j+4 .. j+7] */
        vmovupd (%r11), %ymm4           /* x[j .. j+3] */
        vmovupd 32(%r11), %ymm5         /* x[j+4 .. j+7] */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rax
        addq    $64, %r11
        subq    $8, %r9
        cmpq    $8, %r9
        jae     .Lvec

.Lscalar:
        testq   %r9, %r9
        je      .Lreduce
        .p2align 4
.Lsloop:
        vmovsd  (%rax), %xmm2           /* L[i*n + j] */
        vmulsd  (%r11), %xmm2, %xmm2    /* * x[j] */
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $8, %rax
        addq    $8, %r11
        decq    %r9
        jne     .Lsloop

.Lreduce:
        vextractf128 $1, %ymm0, %xmm2   /* fold accumulator A */
        vextractf128 $1, %ymm1, %xmm3   /* fold accumulator B */
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* 2 partial sums left */
        vunpckhpd %xmm0, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0     /* full vector sum */
        vaddsd  %xmm7, %xmm0, %xmm0     /* plus scalar tail */
        vmovsd  %xmm0, (%rcx)           /* y[i] = ... */

        leaq    (%rsi, %rdi, 8), %rsi   /* L += n rows (row-major) */
        addq    $8, %rcx                /* y++ */
        incq    %r8                     /* i++ */
        cmpq    %rdi, %r8
        jb      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section        .note.GNU-stack,"",@progbits
