/*
 * double dot(long n, const double *x, const double *y)
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 * AVX / AVX2 only (no AVX-512, no FMA3), no calls, no stack usage.
 *
 * %rdi = n, %rsi = x, %rdx = y, result in %xmm0.
 *
 * Main loop consumes 8 doubles (2 x 256-bit vectors) per iteration,
 * then at most one 4-double block, one 2-double block and one scalar
 * double, all folded into vector accumulators and reduced once at the end.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* ---- setup: split n into 8-element blocks and remainder ---- */
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* rcx = n / 8   (loop trip count) */
        andq    $7, %rdi                /* rdi = n % 8   (tail count)      */

        /* ---- accumulators ---- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator A (4 lanes)  */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator B (4 lanes)  */
        vxorpd  %xmm4, %xmm4, %xmm4     /* 2-element tail accumulator      */
        vxorpd  %xmm5, %xmm5, %xmm5     /* scalar tail accumulator         */

        testq   %rcx, %rcx
        je      .Ltail4

        .p2align 4
.Lloop:
        /* 8 elements per iteration: x[i..i+3], x[i+4..i+7] and y likewise */
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd  (%rdx), %ymm2, %ymm2
        vmulpd  32(%rdx), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi               /* 8 doubles * 8 bytes = 64        */
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lloop

        /* ---- tail: 4 doubles (one 256-bit block) ---- */
.Ltail4:
        testb   $4, %dil
        jz      .Ltail2
        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx

        /* ---- tail: 2 doubles (one 128-bit block) ----
         * kept in its own accumulator: a VEX 128-bit op would zero the
         * upper half of %ymm0/%ymm1, destroying their upper lanes.     */
.Ltail2:
        testb   $2, %dil
        jz      .Ltail1
        vmovupd (%rsi), %xmm2
        vmulpd  (%rdx), %xmm2, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm4
        addq    $16, %rsi
        addq    $16, %rdx

        /* ---- tail: one scalar double ---- */
.Ltail1:
        testb   $1, %dil
        jz      .Lreduce
        vmovsd  (%rsi), %xmm6
        vmulsd  (%rdx), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        /* ---- horizontal reduction into %xmm0 ---- */
.Lreduce:
        vextractf128 $1, %ymm1, %xmm2   /* high 4 lanes of B (as 2 lanes)  */
        vaddpd  %xmm2, %xmm1, %xmm1     /* %xmm1 = 2 partial sums of B     */
        vextractf128 $1, %ymm0, %xmm3   /* high 4 lanes of A               */
        vaddpd  %xmm3, %xmm0, %xmm0     /* %xmm0 = 2 partial sums of A     */
        vaddpd  %xmm1, %xmm0, %xmm0     /* all 8 vector lanes combined     */
        vaddpd  %xmm4, %xmm0, %xmm0     /* merge 2-element tail (lane-wise)*/
        vpermilpd $1, %xmm0, %xmm1      /* swap the two remaining lanes    */
        vaddsd  %xmm1, %xmm0, %xmm0     /* scalar sum of the vector part   */
        vaddsd  %xmm5, %xmm0, %xmm0     /* add 1-element tail              */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
