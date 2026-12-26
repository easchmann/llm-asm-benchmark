/* nrm2.S — double nrm2(long n, const double *x)
 *
 * Computes sqrt( sum_{i=0}^{n-1} x[i]*x[i] ) using AVX2 vector math
 * (4 doubles per ymm register), 2x unrolled, with a 4-wide block and a
 * scalar tail for the remaining 0..3 elements.
 *
 * System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
 * No callee-saved registers are touched, no calls, no stack usage.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 5
nrm2:
        /* zero the vector accumulators ymm0/ymm1 and the scalar tail xmm4 */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %xmm4, %xmm4, %xmm4

        cmpq    $8, %rdi
        jl      .Ldo4

        /* main loop: 8 doubles (64 bytes) per iteration */
        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm2           /* x[p+0 .. p+3]   */
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm3         /* x[p+4 .. p+7]   */
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        addq    $64, %rsi
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lloop8

.Ldo4:
        cmpq    $4, %rdi
        jl      .Ltail

        /* one 4-double block */
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        subq    $4, %rdi

.Ltail:
        testq   %rdi, %rdi
        jz      .Lreduce

        /* scalar tail: 0..3 elements, one 8-byte load each */
        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lloop1

.Lreduce:
        /* horizontal reduction of ymm0 + ymm1, then + scalar tail */
        vaddpd      %ymm1, %ymm0, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd      %xmm3, %xmm2, %xmm2      /* 2 lanes  */
        vshufpd     $1, %xmm2, %xmm2, %xmm3  /* broadcast lane 1 */
        vaddsd      %xmm3, %xmm2, %xmm2      /* single scalar  */
        vaddsd      %xmm4, %xmm2, %xmm2      /* + tail sum     */
        vsqrtsd     %xmm2, %xmm2, %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
