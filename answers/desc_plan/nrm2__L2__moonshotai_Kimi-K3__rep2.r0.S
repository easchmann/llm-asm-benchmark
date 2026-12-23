/* nrm2.S
 *
 * double nrm2(long n, const double *x)
 *
 * Returns the Euclidean norm ||x||_2 = sqrt(sum_i x[i]^2).
 *
 * System V AMD64 ABI:
 *   %rdi = n (long, n >= 1)
 *   %rsi = x (const double *)
 *   result returned in %xmm0
 *
 * Leaf function: no calls, no stack use, no callee-saved registers touched.
 * Uses AVX (256-bit) only; no AVX-512, no FMA.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* i = 0 (%rcx); n8 = n rounded down to multiple of 8 (%rdx) */
    xorl    %ecx, %ecx
    movq    %rdi, %rdx
    andq    $-8, %rdx               /* n8 = n & -8 */

    /* two 256-bit accumulators (four partial sums each) */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator A */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator B */

    /* ---- main loop: 8 elements per iteration, while i < n8 ---- */
.Lloop8:
    cmpq    %rdx, %rcx
    jge     .Lloop8_done
    vmovupd (%rsi,%rcx,8), %ymm2    /* x[i..i+3]   */
    vmovupd 32(%rsi,%rcx,8), %ymm3  /* x[i+4..i+7] */
    vmulpd  %ymm2, %ymm2, %ymm2     /* square */
    vmulpd  %ymm3, %ymm3, %ymm3     /* square */
    vaddpd  %ymm2, %ymm0, %ymm0     /* A += x[i..i+3]^2   */
    vaddpd  %ymm3, %ymm1, %ymm1     /* B += x[i+4..i+7]^2 */
    addq    $8, %rcx
    jmp     .Lloop8
.Lloop8_done:

    /* merge accumulator B into A */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- optional 4-element step: runs iff bit 2 of n is set ----
       (at this point n - i is in 0..7; it is >= 4 exactly when (n & 4) != 0) */
    testq   $4, %rdi
    jz      .Lskip4
    vmovupd (%rsi,%rcx,8), %ymm2    /* x[i..i+3] */
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
.Lskip4:

    /* ---- horizontal reduction of %ymm0 into scalar in %xmm0 ---- */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits (lanes 2,3) */
    vaddpd  %xmm1, %xmm0, %xmm0     /* lanes 0+2 (low), 1+3 (high) */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 low = old high lane */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 low = total of vector part */

    /* ---- scalar tail: at most 3 elements, while i < n ---- */
.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ltail_done
    vmovsd  (%rsi,%rcx,8), %xmm1    /* x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1     /* square */
    vaddsd  %xmm1, %xmm0, %xmm0     /* total += x[i]^2 */
    incq    %rcx
    jmp     .Ltail
.Ltail_done:

    /* result = sqrt(total), returned in %xmm0 */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper                      /* avoid AVX/SSE transition penalty */
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
