/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j] for i = 0..n-1
 * using the lower triangle of the row-major matrix L.
 *
 * System V AMD64 ABI: rdi = n, rsi = L, rdx = x, rcx = y.
 * Uses AVX (256-bit) with 4 accumulator vectors (16 doubles/iter),
 * a 4-wide loop, and a scalar tail.
 */
    .text
    .globl trmv
    .align 16
trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y (y advanced 8 bytes per row) */
    mov  $1, %r11                 /* len = number of elements in current row (starts at 1) */

.Louter:
    mov  %rsi, %r8                /* r8 = pointer to start of current row of L */
    mov  %r11, %r9                /* r9 = remaining elements to process in this row */
    mov  %rdx, %r10               /* r10 = pointer into x */
    vxorps %ymm0, %ymm0, %ymm0    /* accumulator 0 */
    vxorps %ymm1, %ymm1, %ymm1    /* accumulator 1 */
    vxorps %ymm2, %ymm2, %ymm2    /* accumulator 2 */
    vxorps %ymm3, %ymm3, %ymm3    /* accumulator 3 */
    vxorps %xmm10, %xmm10, %xmm10 /* scalar accumulator for tail */

    cmp  $16, %r9
    jb   .Lmed

.Lbig:                            /* process 16 doubles per iteration */
    vmovupd  0(%r8),  %ymm4
    vmovupd 32(%r8),  %ymm5
    vmovupd 64(%r8),  %ymm6
    vmovupd 96(%r8),  %ymm7
    vmulpd   0(%r10), %ymm4, %ymm4
    vmulpd  32(%r10), %ymm5, %ymm5
    vmulpd  64(%r10), %ymm6, %ymm6
    vmulpd  96(%r10), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add  $128, %r8
    add  $128, %r10
    sub  $16, %r9
    cmp  $16, %r9
    jae  .Lbig

.Lmed:                            /* process 4 doubles per iteration */
    cmp  $4, %r9
    jb   .Ltail
.Lmed_loop:
    vmovupd  0(%r8),  %ymm4
    vmulpd   0(%r10), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add  $32, %r8
    add  $32, %r10
    sub  $4, %r9
    cmp  $4, %r9
    jae  .Lmed_loop

.Ltail:                           /* scalar handling of 1..3 remaining elements */
    test %r9, %r9
    je   .Lstore
.Ltail_loop:
    vmovsd  0(%r8),  %xmm4
    vmulsd  0(%r10), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm10, %xmm10
    add  $8, %r8
    add  $8, %r10
    dec  %r9
    jnz  .Ltail_loop

.Lstore:                          /* horizontal reduction of ymm0..ymm3 */
    vextractf128 $1, %ymm0, %xmm1
    vextractf128 $0, %ymm0, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm1
    vextractf128 $0, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm2, %xmm1
    vextractf128 $0, %ymm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %ymm3, %xmm1
    vextractf128 $0, %ymm3, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1     /* xmm1 = high double of xmm0 */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm10, %xmm0, %xmm0      /* add scalar tail sum */
    vmovsd  %xmm0, 0(%rcx)            /* y[i] = result */

    /* advance to next row */
    add  $8, %rcx                     /* next y element */
    lea  (%rsi,%rdi,8), %rsi          /* L row pointer += n*8 */
    inc  %r11                         /* len++ */
    cmp  %rdi, %r11
    jbe  .Louter                      /* while len <= n */
    ret
