/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]^2).
 *
 * AT&T syntax, System V AMD64 ABI, Linux.
 * Uses AVX + FMA3 (no AVX-512). No calls, no stack frame.
 *
 * Input:  n  -> RDI (n >= 1)
 *         x  -> RSI
 * Output: result in XMM0
 */
    .text
    .globl nrm2
    .type   nrm2, @function
nrm2:
    /* rdx = n (kept for block/tail computations) */
    movq    %rdi, %rdx

    /* Zero all accumulators: ymm1..ymm4 (vector partials) and xmm5 (tail) */
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3
    vpxor   %ymm4, %ymm4, %ymm4
    vpxor   %xmm5, %xmm5, %xmm5

    /*
     * Phase A — main loop: 16 doubles per iteration
     * (4 x 32-byte vectors, one per accumulator).
     * Iteration count = floor(n / 16).
     */
    movq    %rdx, %rax
    shrq    $4, %rax
    testq   %rax, %rax
    jz      .Lblocks

.Lmain_loop:
    vmovupd    (%rsi), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm1     /* ymm1 += ymm0 * ymm0 */
    vmovupd    32(%rsi), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm2
    vmovupd    64(%rsi), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm3
    vmovupd    96(%rsi), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm4
    addq       $128, %rsi
    decq       %rax
    jnz        .Lmain_loop

    /*
     * Phase B — cleanup loop: remaining 4-double blocks
     * (n mod 16)/4 blocks, accumulated into ymm1.
     */
.Lblocks:
    movq    %rdx, %rcx
    shrq    $2, %rcx
    andq    $3, %rcx                    /* leftover whole 4-blocks */
    testq   %rcx, %rcx
    jz      .Ltail

.Lblock_loop:
    vmovupd    (%rsi), %ymm0
    vfmadd231pd %ymm0, %ymm0, %ymm1
    addq       $32, %rsi
    decq       %rcx
    jnz        .Lblock_loop

    /*
     * Phase C — scalar tail: last n mod 4 doubles (0..3).
     */
.Ltail:
    movq    %rdx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lreduce

.Ltail_loop:
    vmovsd     (%rsi), %xmm0
    vfmadd231sd %xmm0, %xmm0, %xmm5     /* xmm5 += x * x */
    addq       $8, %rsi
    decq       %rax
    jnz        .Ltail_loop

    /*
     * Final reduction:
     * combine the four vector accumulators, do the 4-lane horizontal
     * reduction, add the scalar tail, take the square root.
     */
.Lreduce:
    vaddpd        %ymm2, %ymm1, %ymm1
    vaddpd        %ymm3, %ymm1, %ymm1
    vaddpd        %ymm4, %ymm1, %ymm1
    vextractf128  $1, %ymm1, %xmm2      /* xmm2 = s2:s3 */
    vaddpd        %xmm2, %xmm1, %xmm1   /* xmm1 = (s0+s2):(s1+s3) */
    vhaddpd       %xmm1, %xmm1, %xmm1   /* xmm1[0] = total vector sum */
    vaddsd        %xmm5, %xmm1, %xmm1   /* add scalar tail sum */
    vsqrtsd       %xmm1, %xmm1, %xmm0   /* result in XMM0 */

    vzeroupper
    ret

    .size   nrm2, . - nrm2
