/* call-id: 017473 */
/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt( sum_{i=0}^{n-1} x[i]^2 ).
 *
 * System V AMD64: n in %rdi, x in %rsi, result returned in %xmm0.
 * Uses AVX (256-bit) for the main loop, AVX scalar ops for the tail.
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    mov     %rdi, %rcx                    /* %rcx = n (elements remaining)  */
    vxorpd  %ymm3, %ymm3, %ymm3           /* vector accumulator #1 = 0      */
    vxorpd  %ymm4, %ymm4, %ymm4           /* vector accumulator #2 = 0      */
    vxorpd  %xmm2, %xmm2, %xmm2           /* scalar accumulator (tail) = 0  */

    /* ---- main loop: 8 doubles (two 4-lane blocks) per iteration ---- */
    cmp     $8, %rcx
    jb      .Lvec4
.Lloop8:
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm0, %ymm0, %ymm0           /* square 4 lanes                 */
    vmulpd  %ymm1, %ymm1, %ymm1           /* square 4 lanes                 */
    vaddpd  %ymm0, %ymm3, %ymm3           /* acc1 += squares                */
    vaddpd  %ymm1, %ymm4, %ymm4           /* acc2 += squares                */
    add     $64, %rsi
    sub     $8, %rcx
    cmp     $8, %rcx
    jae     .Lloop8

    /* ---- one 4-lane block if 4 elements remain ---- */
.Lvec4:
    cmp     $4, %rcx
    jb      .Ltail
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    add     $32, %rsi
    sub     $4, %rcx

    /* ---- scalar tail: up to 3 remaining doubles ---- */
.Ltail:
    test    %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    add     $8, %rsi
    dec     %rcx
    jnz     .Ltail_loop

    /* ---- horizontal reduction + square root ---- */
.Ldone:
    vaddpd  %ymm4, %ymm3, %ymm3           /* combine the two accumulators   */
    vextractf128 $1, %ymm3, %xmm0         /* high two lanes                 */
    vaddpd  %xmm3, %xmm0, %xmm0           /* low + high, pair-wise          */
    vunpckhpd %xmm0, %xmm0, %xmm1         /* %xmm1 = high double of %xmm0   */
    vaddsd  %xmm1, %xmm0, %xmm0           /* total sum of squares           */
    vaddsd  %xmm2, %xmm0, %xmm0           /* add scalar-tail contribution   */
    vsqrtsd %xmm0, %xmm0, %xmm0           /* result = sqrt(sum)             */

    vzeroupper
    ret
    .size   nrm2, .-nrm2
