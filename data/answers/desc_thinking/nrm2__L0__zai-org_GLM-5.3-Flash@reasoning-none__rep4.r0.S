/*
 * double nrm2(long n, const double *x);
 *
 * Computes  sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 ).
 *
 * System V AMD64 calling convention:
 *   %rdi = n (long, n >= 1)
 *   %rsi = pointer to the n-element array of doubles
 *   returns the double result in %xmm0
 *
 * Only SSE2/AVX/AVX2 (no AVX-512, no external calls).
 * Works for any runtime value of n.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /*
         * Accumulators (all caller-saved, no frame needed):
         *   ymm8..ymm11 : four 4-lane accumulators for the 16-wide main loop
         *   ymm12       : accumulator for the 4-wide tail loop
         *   xmm13       : scalar accumulator for the 1..3 element tail
         */
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %xmm13, %xmm13, %xmm13

        movq    %rdi, %rax              /* rax = elements remaining   */

        cmpq    $16, %rax
        jl      .Ltail16                /* fewer than 16 elements     */

        /* ---------------- main loop: 16 doubles per iteration -------- */
.Lloop16:
        vmovupd   (%rsi), %ymm0
        vmovupd  32(%rsi), %ymm1
        vmovupd  64(%rsi), %ymm2
        vmovupd  96(%rsi), %ymm3
        vmulpd   %ymm0, %ymm0,  %ymm0
        vmulpd   %ymm1, %ymm1,  %ymm1
        vmulpd   %ymm2, %ymm2,  %ymm2
        vmulpd   %ymm3, %ymm3,  %ymm3
        vaddpd   %ymm0, %ymm8,  %ymm8
        vaddpd   %ymm1, %ymm9,  %ymm9
        vaddpd   %ymm2, %ymm10, %ymm10
        vaddpd   %ymm3, %ymm11, %ymm11
        addq     $128, %rsi
        subq     $16,  %rax
        cmpq     $16,  %rax
        jge      .Lloop16

.Ltail16:
        /* ---------------- 4-wide tail -------------------------------- */
        cmpq    $4, %rax
        jl      .Ltail_scalar
.Lloop4:
        vmovupd (%rsi), %ymm0
        vmulpd  %ymm0, %ymm0,  %ymm0
        vaddpd  %ymm0, %ymm12, %ymm12
        addq    $32, %rsi
        subq    $4,  %rax
        cmpq    $4,  %rax
        jge     .Lloop4

.Ltail_scalar:
        /* ---------------- scalar tail (1..3 elements) ---------------- */
        testq   %rax, %rax
        jle     .Lreduce
.Lloop1:
        vmovsd  (%rsi), %xmm0
        vmulsd  %xmm0, %xmm0,  %xmm0
        vaddsd  %xmm0, %xmm13, %xmm13
        addq    $8,  %rsi
        decq    %rax
        jnz     .Lloop1

.Lreduce:
        /* Combine the four 4-lane accumulators pairwise. */
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8,  %ymm8
        vaddpd  %ymm12, %ymm8,  %ymm8

        /* Horizontal sum of the remaining 4 lanes (binary tree). */
        vextractf128  $1, %ymm8, %xmm0
        vaddpd        %xmm0, %xmm8, %xmm0    /* [b0+b2, b1+b3]        */
        vhaddpd       %xmm0, %xmm0, %xmm0    /* total in both lanes   */

        /* Add the scalar-tail accumulator (last elements in memory
           order) and take the square root. */
        vaddsd  %xmm13, %xmm0, %xmm0
        vsqrtsd %xmm0,  %xmm0, %xmm0

        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
