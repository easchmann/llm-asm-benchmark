/* double dot(long n, const double *x, const double *y)
 *
 * x86-64, SysV AMD64 ABI, GNU as (AT&T syntax), Linux.
 *   %rdi = n, %rsi = x, %rdx = y, result in %xmm0.
 * Uses SSE2 / AVX / AVX2 only (no FMA, no AVX-512).
 * No other function is called; no stack is used; no callee-saved
 * registers are touched, therefore no prologue/epilogue is needed.
 *
 * Consumption phases:
 *   A) 16 elements / iteration  (4 x 256-bit vectors, 4 accumulators)
 *   B)  4 elements / iteration  (1 x 256-bit vector)
 *   C)  1 element  / iteration  (scalar double)
 * Every body only runs while its own element count is still available,
 * so no read ever goes past x[n-1] / y[n-1] and nothing is missed.
 */

        .text
        .type   dot,@function
        .globl  dot
dot:
        /* zero the whole YMM accumulators (VEX -> also clears upper halves) */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

/* ---------- Phase A: bulk, 16 elements per iteration ---------- */
        cmpq    $16, %rdi
        jl      .LphaseB

.Lloop16:
        vmovupd (%rsi),      %ymm4
        vmovupd (%rdx),      %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd 32(%rsi),    %ymm4
        vmovupd 32(%rdx),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%rsi),    %ymm4
        vmovupd 64(%rdx),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi),    %ymm4
        vmovupd 96(%rdx),    %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rdi
        cmpq    $16,  %rdi
        jge     .Lloop16

        /* fold the four accumulators into %ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

/* ---------- Phase B: 4 elements per iteration ---------- */
.LphaseB:
        cmpq    $4, %rdi
        jl      .Lreduce

.Lloop4:
        vmovupd (%rsi),   %ymm4
        vmovupd (%rdx),   %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4,  %rdi
        cmpq    $4,  %rdi
        jge     .Lloop4

/* ---------- horizontal reduction of the 4 lanes ---------- */
.Lreduce:
        vextractf128  $1, %ymm0, %xmm1      /* high 128 bits        */
        vaddpd        %xmm1, %xmm0, %xmm0   /* [s0+s2, s1+s3]       */
        vpermilpd     $1, %xmm0, %xmm1      /* swap the two lanes   */
        vaddsd        %xmm1, %xmm0, %xmm0   /* full scalar sum      */

/* ---------- Phase C: scalar tail (n mod 4 elements) ---------- */
.Ltail:
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop1:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Lloop1

.Ldone:
        /* result (dot product) in the low 64 bits of %xmm0 */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
