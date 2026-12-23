/*
 * double nrm2(long n, const double *x)
 *
 * Returns sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * GNU assembler, AT&T syntax, x86-64 (System V AMD64 ABI), Linux.
 *
 * The sum of squares is accumulated with four independent AVX (VEX.256)
 * accumulators over 16 doubles per iteration, followed by a scalar loop for
 * the remaining (n & 15) elements and a horizontal reduction.  The single
 * square root is taken with vsqrtsd.  No function is called.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /*
         * rdi = n (n >= 1)
         * rsi = x
         *
         * All registers used here are caller-saved, so no callee-saved
         * register has to be saved and no stack space is needed.
         */
        leaq    (%rsi, %rdi, 8), %rdx      /* end = x + n                 */
        movq    %rdi, %rcx
        shrq    $4, %rcx                   /* # of 16-double blocks       */

        /* four independent vector accumulators (hides the add latency)  */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4

        testq   %rcx, %rcx
        jz      .Ltail

        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm0              /* 4 unaligned doubles each    */
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        addq    $128, %rsi

        vmulpd  %ymm0, %ymm0, %ymm0        /* square each block           */
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7

        vaddpd  %ymm0, %ymm1, %ymm1        /* accumulate                  */
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm3, %ymm3
        vaddpd  %ymm7, %ymm4, %ymm4

        decq    %rcx
        jnz     .Lloop

        /* ---- remaining up to 15 elements (scalar tail) ---------------- */
.Ltail:
        vpxor   %xmm13, %xmm13, %xmm13
.Ltail_loop:
        cmpq    %rdx, %rsi
        jae     .Lreduce
        vmovsd  (%rsi), %xmm0
        addq    $8, %rsi
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm13, %xmm13
        jmp     .Ltail_loop

        /* ---- horizontal reduction of the four accumulators ------------- */
.Lreduce:
        vaddpd  %ymm2, %ymm1, %ymm1        /* sum of the 4 accumulators   */
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        vextractf128 $1, %ymm1, %xmm0      /* fold upper 4 lanes down     */
        vaddpd  %xmm0, %xmm1, %xmm1        /* xmm1 = [p0, p1]             */
        vpermilpd $1, %xmm1, %xmm0         /* xmm0 = [p1, p0]             */
        vaddsd  %xmm0, %xmm1, %xmm0        /* total of the vector part    */
        vaddsd  %xmm13, %xmm0, %xmm0       /* plus the scalar tail        */

        vsqrtsd %xmm0, %xmm0, %xmm0        /* sqrt(sum of squares)        */
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
