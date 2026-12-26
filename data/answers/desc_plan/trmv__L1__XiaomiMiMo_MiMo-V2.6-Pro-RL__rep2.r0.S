/*
 * trmv — lower-triangular matrix-vector product
 *
 *   void trmv(long n, const double *L, const double *x, double *y)
 *
 *   L is n x n, row-major; only j <= i is meaningful.
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y.
 * Uses only caller-saved registers, no stack, no calls.
 * AVX (256-bit double) vectorization, AVX-512 not used.
 */

        .text
        .p2align 5
        .globl  trmv
        .type   trmv, @function
trmv:
        /* r10 = row stride of L in bytes = 8*n (64-bit throughout) */
        movq    %rdi, %r10
        salq    $3, %r10

        xorl    %r11d, %r11d            /* i = 0 */

        .p2align 4
.Lrow:                                  /* outer loop over rows */
        cmpq    %rdi, %r11
        jae     .Ldone

        leaq    1(%r11), %r9            /* r9 = len = i+1  (columns 0..i) */
        movq    %r9, %rax
        andq    $-8, %rax               /* rax = wide = len & ~7  */
                                        /* (a chunk is needed iff len & 4 != 0) */
        vpxor   %ymm0, %ymm0, %ymm0     /* accumulator A  */
        vpxor   %ymm1, %ymm1, %ymm1     /* accumulator B  */
        vpxor   %ymm2, %ymm2, %ymm2     /* scalar tail    */
        xorq    %r8, %r8                /* j = 0 */

        cmpq    %rax, %r8
        jae     .Lchunk                 /* wide == 0 for len < 8 */

        .p2align 4
.LloopA:                                /* 8-wide unrolled vector loop */
        vmovupd (%rsi,%r8,8),    %ymm3  /* L[i][j .. j+3]   */
        vmovupd (%rdx,%r8,8),    %ymm4  /* x[j .. j+3]      */
        vmovupd 32(%rsi,%r8,8),  %ymm5  /* L[i][j+4 .. j+7] */
        vmovupd 32(%rdx,%r8,8),  %ymm6  /* x[j+4 .. j+7]    */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %r8
        cmpq    %rax, %r8
        jb      .LloopA

.Lchunk:                                /* j == wide here */
        testq   $4, %r9                 /* len & 7 >= 4  <=>  bit 2 of len set */
        jz      .Ltail
        vmovupd (%rsi,%r8,8), %ymm3     /* L[i][wide .. wide+3] */
        vmovupd (%rdx,%r8,8), %ymm4     /* x[wide .. wide+3]    */
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $4, %r8                 /* j = vec = len & ~3 */

.Ltail:                                 /* 0..3 scalar elements */
        cmpq    %r9, %r8
        jae     .Lreduce
.Lscalar:
        vmovsd  (%rsi,%r8,8), %xmm3     /* L[i][j] */
        vmulsd  (%rdx,%r8,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %r8
        cmpq    %r9, %r8
        jb      .Lscalar

.Lreduce:                               /* fold accumulators and store y[i] */
        vaddpd    %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd    %xmm1, %xmm0, %xmm0   /* 2 partial sums */
        vshufpd   $1, %xmm0, %xmm0, %xmm1
        vaddsd    %xmm1, %xmm0, %xmm0   /* full vector sum */
        vaddsd    %xmm2, %xmm0, %xmm0   /* plus scalar tail */
        vmovsd    %xmm0, (%rcx)

        addq    %r10, %rsi              /* next row of L: += 8n */
        addq    $8, %rcx                /* next y element       */
        addq    $1, %r11                /* i++                  */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv
