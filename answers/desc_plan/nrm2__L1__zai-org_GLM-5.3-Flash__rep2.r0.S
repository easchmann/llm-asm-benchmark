/* nrm2(long n, const double *x) -> sqrt(sum of x[i]^2)
 * System V AMD64, AT&T syntax. Uses AVX (no AVX-512).
 * rdi = n, rsi = x, return in xmm0.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* zero vector accumulators and scalar tail accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    /* rdx = n & 3 (tail count), rdi = n >> 2 (vector block count) */
    movq    %rdi, %rdx
    andq    $3, %rdx
    shrq    $2, %rdi

    /* if the block count is odd, handle one 4-double block up front
       so the main loop can process two blocks per iteration,
       alternating between the two accumulators */
    testb   $1, %dil
    je      .Lpairs
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rsi
.Lpairs:
    shrq    $1, %rdi                 /* number of 2-block iterations */
    je      .Ltail
.Lvloop:
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %rsi
    decq    %rdi
    jne     .Lvloop

.Ltail:
    /* scalar tail: rdx elements (0..3), rsi already points past vector part */
    vxorpd  %xmm2, %xmm2, %xmm2
    testq   %rdx, %rdx
    je      .Lreduce
.Ltloop:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rsi
    decq    %rdx
    jne     .Ltloop

.Lreduce:
    /* combine the two 4-wide partial sums */
    vaddpd      %ymm1, %ymm0, %ymm0      /* ymm0 = [p0..p3] merged        */
    vextractf128 $1, %ymm0, %xmm1         /* xmm1 = [p2, p3]               */
    vaddpd      %xmm1, %xmm0, %xmm0       /* xmm0 = [p0+p2, p1+p3]         */
    vmovhlps    %xmm0, %xmm0, %xmm1       /* xmm1 low  = p1+p3             */
    vaddsd      %xmm1, %xmm0, %xmm0       /* xmm0 low = grand vector sum   */
    vaddsd      %xmm2, %xmm0, %xmm0       /* add scalar tail sum           */
    vsqrtsd     %xmm0, %xmm0, %xmm0       /* result = sqrt(sum)            */
    vzeroupper
    ret
    .size nrm2, .-nrm2
