/*
 * double nrm2(long n, const double *x);
 *
 * Returns the Euclidean norm  ||x||_2 = sqrt( sum_i x[i]^2 ).
 *
 * System V AMD64 ABI:
 *   arg n -> %rdi, arg x -> %rsi, result -> %xmm0 (double).
 *
 * Implementation notes:
 *   - AVX (256-bit) vectorized accumulation over 16-byte-mapped... unaligned
 *     data using vmovupd (no alignment assumption on x, no AVX-512).
 *   - Two independent ymm accumulators in the 8-wide loop to hide add latency,
 *     a 4-wide loop for the next multiple of 4, and a scalar loop for the
 *     remaining 1..3 elements.
 *   - Horizontal reduction with vextractf128/vaddpd/vhaddpd, tail added
 *     with vaddsd, final sqrt with vsqrtsd.
 *   - No external calls, no stack use; all clobbered regs are caller-saved.
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    movq    %rdi, %rax              /* %rax = remaining element count    */
    movq    %rsi, %rdx              /* %rdx = pointer into x             */

    /* zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0: vector accumulator #1       */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1: vector accumulator #2       */
    vxorpd  %xmm2, %xmm2, %xmm2     /* acc2: scalar accumulator (tail)   */

    /* ---- main loop: 8 doubles per iteration ---- */
    cmpq    $8, %rax
    jb      .Lmid                   /* fewer than 8 elements -> skip     */
.Lloop8:
    vmovupd   (%rdx),  %ymm3        /* load x[i..i+3]                    */
    vmovupd  32(%rdx), %ymm4        /* load x[i+4..i+7]                  */
    vmulpd   %ymm3, %ymm3, %ymm3    /* square                            */
    vmulpd   %ymm4, %ymm4, %ymm4    /* square                            */
    vaddpd   %ymm3, %ymm0, %ymm0    /* acc0 += squares                   */
    vaddpd   %ymm4, %ymm1, %ymm1    /* acc1 += squares                   */
    addq     $64, %rdx
    subq     $8, %rax
    cmpq     $8, %rax
    jae      .Lloop8

    /* ---- middle loop: 4 doubles per iteration ---- */
.Lmid:
    cmpq    $4, %rax
    jb      .Ltail                  /* fewer than 4 elements -> tail     */
.Lloop4:
    vmovupd (%rdx), %ymm3           /* load x[i..i+3]                    */
    vmulpd  %ymm3, %ymm3, %ymm3     /* square                            */
    vaddpd  %ymm3, %ymm0, %ymm0     /* acc0 += squares                   */
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lloop4

    /* ---- tail loop: remaining 1..3 doubles, scalar ---- */
.Ltail:
    testq   %rax, %rax
    je      .Lreduce
.Ltail_loop:
    vmovsd  (%rdx), %xmm3           /* load x[i]                         */
    vmulsd  %xmm3, %xmm3, %xmm3     /* square                            */
    vaddsd  %xmm3, %xmm2, %xmm2     /* acc2 += square                    */
    addq    $8, %rdx
    subq    $1, %rax
    jne     .Ltail_loop

    /* ---- horizontal reduction + sqrt ---- */
.Lreduce:
    vaddpd       %ymm1, %ymm0, %ymm0  /* combine the two accumulators   */
    vextractf128 $1, %ymm0, %xmm1     /* high half                      */
    vaddpd       %xmm1, %xmm0, %xmm0  /* lane: [s0+s2, s1+s3]           */
    vhaddpd      %xmm0, %xmm0, %xmm0  /* both lanes: grand total        */
    vaddsd       %xmm2, %xmm0, %xmm0  /* add scalar tail                */
    vsqrtsd      %xmm0, %xmm0, %xmm0  /* result = sqrt(total)           */

    vzeroupper
    ret
    .size   nrm2, .-nrm2
