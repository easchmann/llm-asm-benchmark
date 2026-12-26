/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]      (i = 0 .. n-1)
 *
 * L is row-major n x n; only the lower triangle (j <= i) is used.
 *
 * Register map (SysV: rdi = n, rsi = L, rdx = x, rcx = y):
 *   r9  = n
 *   rax = 8*n              (byte stride of one row of L)
 *   r10 = i                (row index)
 *   rsi = &L[i*n]          (row base pointer, + 8n after each row)
 *   rcx = &y[i]            (advanced by 8 after each row)
 *   rdx = &x[0]            (constant)
 *   r11 = running pointer into the current row of L
 *   r8  = running pointer into x
 *   rdi = number of elements of the current row still to process
 *   ymm0..ymm7   accumulators (4 doubles each)
 *   ymm8..ymm11  temporaries
 *   ymm12[0]     scalar tail accumulator
 *
 * Element j is always accessed with 0 <= j <= i <= n-1, so nothing is ever
 * read outside L and x, independent of n or of the arrays' alignment.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align    5
trmv:
        movq    %rdi, %r9               /* r9 = n                       */
        movq    %rdi, %rax
        shlq    $3, %rax                /* rax = 8 * n                  */
        xorl    %r10d, %r10d            /* r10 = i = 0                  */
        cmpq    %r9, %r10
        jae     .Lexit

        .p2align    5
.Lrow:                                  /* ---------------------------- */
        movq    %r10, %rdi
        addq    $1, %rdi                /* len = i + 1                  */
        movq    %rsi, %r11              /* r11 = &L[i*n]                */
        movq    %rdx, %r8               /* r8  = &x[0]                  */

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7
        vpxor   %ymm12, %ymm12, %ymm12

        cmpq    $32, %rdi
        jb      .Lrest16

        .p2align    5
.Lloop32:                               /* 32 elements, 8 accumulators  */
        vmovupd 0(%r11), %ymm8
        vmulpd  0(%r8), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0

        vmovupd 32(%r11), %ymm9
        vmulpd  32(%r8), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1

        vmovupd 64(%r11), %ymm10
        vmulpd  64(%r8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2

        vmovupd 96(%r11), %ymm11
        vmulpd  96(%r8), %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        vmovupd 128(%r11), %ymm8
        vmulpd  128(%r8), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4

        vmovupd 160(%r11), %ymm9
        vmulpd  160(%r8), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm5, %ymm5

        vmovupd 192(%r11), %ymm10
        vmulpd  192(%r8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6

        vmovupd 224(%r11), %ymm11
        vmulpd  224(%r8), %ymm11, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7

        addq    $256, %r11
        addq    $256, %r8
        subq    $32, %rdi
        cmpq    $32, %rdi
        jae     .Lloop32

.Lrest16:                               /* at most one block of 16      */
        cmpq    $16, %rdi
        jb      .Lrest4

        vmovupd 0(%r11), %ymm8
        vmulpd  0(%r8), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0

        vmovupd 32(%r11), %ymm9
        vmulpd  32(%r8), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1

        vmovupd 64(%r11), %ymm10
        vmulpd  64(%r8), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2

        vmovupd 96(%r11), %ymm11
        vmulpd  96(%r8), %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $128, %r11
        addq    $128, %r8
        subq    $16, %rdi

.Lrest4:                                /* blocks of 4 (at most 3)      */
        cmpq    $4, %rdi
        jb      .Lrest1

        .p2align    5
.Lloop4:
        vmovupd (%r11), %ymm8
        vmulpd  (%r8), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0

        addq    $32, %r11
        addq    $32, %r8
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lloop4

.Lrest1:                                /* scalar tail (at most 3)      */
        testq   %rdi, %rdi
        jz      .Lstore
.Lloop1:
        vmovsd  (%r11), %xmm8
        vmulsd  (%r8), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm12, %xmm12

        addq    $8, %r11
        addq    $8, %r8
        subq    $1, %rdi
        jnz     .Lloop1

.Lstore:                                /* combine the partial sums     */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0     /* 2 doubles left               */
        vunpckhpd %xmm0, %xmm0, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0     /* 1 double                     */
        vaddsd  %xmm12, %xmm0, %xmm0    /* plus scalar tail             */

        vmovsd  %xmm0, (%rcx)

        addq    $8, %rcx                /* next y element               */
        addq    %rax, %rsi              /* next row of L                */
        addq    $1, %r10
        cmpq    %r9, %r10
        jb      .Lrow

.Lexit:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
