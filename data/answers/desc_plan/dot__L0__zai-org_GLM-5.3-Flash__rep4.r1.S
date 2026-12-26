/* dot(n, x, y) - dot product of two double arrays.
 * double dot(long n, const double *x, const double *y)
 * System V AMD64: n in RDI, x in RSI, y in RDX, result in XMM0.
 * Bulk: AVX 256-bit vmulpd/vaddpd on 4 doubles per iteration.
 * Remainder (n mod 4, up to 3 elements): scalar SSE/AVX loop.
 * No FMA (not permitted), no AVX-512, no calls, no callee-saved regs.
 */

    .text
    .globl dot
    .type  dot, @function

dot:
    /* Zero the accumulator. Zero the full 256-bit register so no
     * stale data can reach the result in any lane. */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Split n:
     *   RAX = m = n & 3   -> number of scalar tail elements
     *   RCX = k = n >> 2  -> number of full 4-double vector blocks */
    movq    %rdi, %rax
    andq    $3, %rax
    movq    %rdi, %rcx
    shrq    $2, %rcx

    /* ---- Vector part ------------------------------------------------ */
    /* If k == 0 (n < 4) skip straight to the scalar tail.
     * RSI/RDX still point at x[0]/y[0], which is exactly where the
     * tail must start in that case. */
    testq   %rcx, %rcx
    jz      .Ltail_check

    /* Invariant on entry to iteration j (j = 0 .. k-1):
     *   RSI -> x[4j], RDX -> y[4j].
     * Each iteration consumes exactly one 4-element block. */
.Lvec_loop:
    vmovupd (%rsi), %ymm2          /* x[4j..4j+3], unaligned load   */
    vmovupd (%rdx), %ymm3          /* y[4j..4j+3], unaligned load   */
    vmulpd  %ymm3, %ymm2, %ymm2    /* elementwise products          */
    vaddpd  %ymm2, %ymm0, %ymm0    /* accumulate (lane l holds elem 4j+l) */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvec_loop

    /* ---- Scalar tail ------------------------------------------------ */

.Ltail_check:
    /* After the vector loop RSI -> x[4k], RDX -> y[4k]; the m = n & 3
     * remaining elements are stored there. Guard against m == 0 so
     * the fall-through does not execute a spurious iteration. */
    testq   %rax, %rax
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm2          /* x[i] */
    vmulsd  (%rdx), %xmm2, %xmm2   /* x[i] * y[i] */
    vaddsd  %xmm2, %xmm0, %xmm0    /* accumulate into low lane of XMM0 */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rax
    jnz     .Ltail_loop

.Ldone:
    /* XMM0 already holds the complete sum (vector part + tail), since
     * both accumulated into the same low lane and no other accumulator
     * is used. Just clear the upper YMM state for the caller. */
    vzeroupper
    ret

    .size dot, .-dot
