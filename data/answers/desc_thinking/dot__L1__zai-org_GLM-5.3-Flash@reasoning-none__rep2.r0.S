/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes s = sum_{i=0}^{n-1} x[i]*y[i] and returns it in xmm0.
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x, rdx = y, return value in xmm0.
 *
 * Strategy:
 *   - main loop: 4 doubles per iteration using AVX (256-bit) with a
 *     single ymm accumulator
 *   - tail loop: remaining 0..3 elements handled with scalar double ops
 *   - horizontal reduction of the ymm accumulator at the end
 *
 * Only caller-saved registers are used. No stack, no calls.
 * No out-of-bounds reads: exact multiples of 4 in the vector loop,
 * scalar loop covers the rest.
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* Zero the accumulators.
     * NOTE: a 128-bit VEX instruction writing an xmm register zeroes the
     * upper half of the corresponding ymm register, so vpxor on %xmm0
     * zeroes the whole of ymm0. */
    vpxor   %xmm0, %xmm0, %xmm0     /* ymm0: 4-lane vector accumulator = 0 */
    vpxor   %xmm4, %xmm4, %xmm4     /* xmm4: scalar tail accumulator = 0  */

    /* Number of full 4-element blocks */
    movq    %rdi, %rax
    shrq    $2, %rax
    jz      .Ltail                  /* n < 4: skip vector loop entirely   */

.Lvec4:
    vmovupd (%rsi), %ymm1           /* load x[i..i+3]                     */
    vmovupd (%rdx), %ymm2           /* load y[i..i+3]                     */
    vmulpd  %ymm2, %ymm1, %ymm1     /* x[i]*y[i], ... x[i+3]*y[i+3]       */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate                         */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $1, %rax
    jne     .Lvec4

.Ltail:
    /* Remaining elements: n mod 4 (rdi is untouched by the vector loop,
     * and if there was no vector loop rsi/rdx still point at x[0]/y[0]). */
    movl    %edi, %r8d
    andl    $3, %r8d
    jz      .Lreduce

.Lscalar:
    vmovsd  (%rsi), %xmm1           /* load x[i]                          */
    vmulsd  (%rdx), %xmm1, %xmm1    /* x[i] * y[i]                        */
    vaddsd  %xmm1, %xmm4, %xmm4     /* accumulate into tail sum           */
    addq    $8, %rsi
    addq    $8, %rdx
    subl    $1, %r8d
    jne     .Lscalar

.Lreduce:
    /* ymm0 holds lane sums [a0 a1 a2 a3]:
     * fold upper 128-bit half into the lower one -> [a0+a2, a1+a3]. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* Fold the two remaining lanes: xmm0[63:0] = (a0+a2)+(a1+a3). */
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* Add the scalar tail contribution. */
    vaddsd  %xmm4, %xmm0, %xmm0
    ret

    .size   dot, .-dot

    /* Mark stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
