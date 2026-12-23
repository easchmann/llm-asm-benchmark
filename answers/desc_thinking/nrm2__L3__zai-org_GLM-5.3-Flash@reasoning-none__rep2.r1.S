/*
 * nrm2.S — double nrm2(long n, const double *x)
 *
 * Returns sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * ABI: System V AMD64 (Linux):  n -> %rdi, x -> %rsi, result (double) -> %xmm0.
 * ISA: AVX (VEX encodings, 256-bit); no AVX-512; no FMA required.
 * No calls, no stack frame; only caller-saved registers are clobbered.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* Zero the accumulators. */
        vxorpd  %xmm0, %xmm0, %xmm0     /* %xmm0 : scalar accumulator (odd leftover)   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* %ymm4 : 4-lane square accumulator (chain A) */
        vxorpd  %ymm5, %ymm5, %ymm5     /* %ymm5 : 4-lane square accumulator (chain B) */
        vxorpd  %xmm6, %xmm6, %xmm6     /* %xmm6 : 2-lane square accumulator (tail)    */

        testq   %rdi, %rdi
        jle     .Ldone                  /* defensive: n <= 0 -> return +0.0 (spec: n >= 1) */

.Lloop8:                                /* ---- main loop: 8 doubles per iteration ---- */
        cmpq    $8, %rdi
        jb      .Ltail
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2     /* x[i]^2, x[i+1]^2, x[i+2]^2, x[i+3]^2 */
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rsi), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2     /* x[i+4]^2, x[i+5]^2, x[i+6]^2, x[i+7]^2 */
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $64, %rsi
        subq    $8, %rdi
        jmp     .Lloop8

.Ltail:                                 /* ---- 4..7 elements left ---- */
        cmpq    $4, %rdi
        jb      .Lrest2
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $32, %rsi
        subq    $4, %rdi

.Lrest2:                                /* ---- 2..3 elements left ---- */
        cmpq    $2, %rdi
        jb      .Llast1
        vmovupd (%rsi), %xmm2
        vmulpd  %xmm2, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6
        addq    $16, %rsi
        subq    $2, %rdi

.Llast1:                                /* ---- 0 or 1 odd element left ---- */
        testq   %rdi, %rdi
        jz      .Lreduce
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

.Lreduce:                               /* ---- horizontal reduction ---- */
        vaddpd  %ymm5, %ymm4, %ymm4     /* merge chains: [A0+B0, A1+B1, A2+B2, A3+B3]  */
        vextractf128 $1, %ymm4, %xmm2   /* high half:    [A2+B2, A3+B3]                */
        vaddpd  %xmm2, %xmm4, %xmm4     /* fold:         [A0+B0+A2+B2, A1+B1+A3+B3]    */
        vhaddpd %xmm4, %xmm4, %xmm4     /* lane 0 = grand total of the 256-bit part    */
        vaddsd  %xmm4, %xmm0, %xmm0
        vhaddpd %xmm6, %xmm6, %xmm6     /* lane 0 = total of the 2-lane tail           */
        vaddsd  %xmm6, %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0     /* sqrt of the sum of squares                  */

.Ldone:
        vzeroupper
        ret
        .size   nrm2, .-nrm2

        /* Mark the stack as non-executable. */
        .section .note.GNU-stack,"",@progbits
