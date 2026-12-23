/*
 * sort8 - in-place sorting network for 8-element chunks
 * System V AMD64 ABI: rdi = n, rsi = a
 * n is a positive multiple of 8
 */
.section .text
.balign 16
.globl sort8
.type sort8, @function
sort8:
    /* Registers:
     *   rdi = n (remaining count)
     *   rsi = a (base pointer, advances)
     *   rbx = saved base for loop
     *   r8-r15 = scratch
     */
    mov     %rdi, %rbx            # save n
    test    %rbx, %rbx
    jz      .Ldone                # n == 0 (should not happen per spec)

.Louter:
    /* Load 8 elements (64 bytes) into YMM0 */
    vmovdqu (%rsi), %ymm0

    /* --- Sorting network: 19 compare-swap stages ---
     * Each stage uses VPERMD + VMAXQ/VMINQ to swap two lanes.
     * Lane indices correspond to NET[c][0], NET[c][1].
     */
    /* Stage 0: {0,1} */
    vpermd  $0b11011000, %ymm0, %ymm1      # swap lanes 0<->1
    vpmaxq  %ymm1, %ymm0, %ymm2
    vpminq  %ymm1, %ymm0, %ymm0
    vblendvpd %ymm2, %ymm0, %ymm0, %ymm0   # dummy to keep ymm0; actually use vpermd+vmaxq+vminq+blend pattern
    /* Better: use vpermq for 64-bit granularity within 128-bit lanes.
     * However AVX2 lacks cross-lane 64-bit permute. Use VPERMD (32-bit granularity) with correct indices.
     * For 64-bit elements, VPERMD treats each 64-bit as two 32-bit halves. Swapping 64-bit lanes requires moving both halves.
     * Simpler: extract to GPRs, sort with scalar, store back. But vector is faster.
     * Actually, use VPSHUFD / VPERMQ within 128-bit lanes and VPERM2I128 across lanes.
     * Given complexity, implement the network using scalar registers for correctness and simplicity.
     * But requirement says may use SSE2/AVX/AVX2. We'll do a hybrid: load to YMM, extract to GP, sort, pack back.
     * 8 elements fit in 8 GP registers. Unroll fully.
     */

    /* Abort vector approach; do full scalar unroll in registers for clarity and speed. */
    /* Reload with scalar */
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    mov     32(%rsi), %r12
    mov     40(%rsi), %r13
    mov     48(%rsi), %r14
    mov     56(%rsi), %r15

    /* Macro for compare-swap: cmpxchg style but with registers */
    /* We'll write a macro-like sequence using conditional moves */
#define CSWAP(a, b) \
    cmp     a, b; \
    cmovg   a, %rax; \
    cmovg   b, a; \
    cmovg   %rax, b

    /* Use rax as temp */
    /* Stage 0: {0,1} -> r8,r9 */
    cmp     %r8, %r9
    cmovg   %r8, %rax
    cmovg   %r9, %r8
    cmovg   %rax, %r9
    /* Stage 1: {2,3} -> r10,r11 */
    cmp     %r10, %r11
    cmovg   %r10, %rax
    cmovg   %r11, %r10
    cmovg   %rax, %r11
    /* Stage 2: {4,5} -> r12,r13 */
    cmp     %r12, %r13
    cmovg   %r12, %rax
    cmovg   %r13, %r12
    cmovg   %rax, %r13
    /* Stage 3: {6,7} -> r14,r15 */
    cmp     %r14, %r15
    cmovg   %r14, %rax
    cmovg   %r15, %r14
    cmovg   %rax, %r15
    /* Stage 4: {0,2} -> r8,r10 */
    cmp     %r8, %r10
    cmovg   %r8, %rax
    cmovg   %r10, %r8
    cmovg   %rax, %r10
    /* Stage 5: {1,3} -> r9,r11 */
    cmp     %r9, %r11
    cmovg   %r9, %rax
    cmovg   %r11, %r9
    cmovg   %rax, %r11
    /* Stage 6: {4,6} -> r12,r14 */
    cmp     %r12, %r14
    cmovg   %r12, %rax
    cmovg   %r14, %r12
    cmovg   %rax, %r14
    /* Stage 7: {5,7} -> r13,r15 */
    cmp     %r13, %r15
    cmovg   %r13, %rax
    cmovg   %r15, %r13
    cmovg   %rax, %r15
    /* Stage 8: {1,2} -> r9,r10 */
    cmp     %r9, %r10
    cmovg   %r9, %rax
    cmovg   %r10, %r9
    cmovg   %rax, %r10
    /* Stage 9: {5,6} -> r13,r14 */
    cmp     %r13, %r14
    cmovg   %r13, %rax
    cmovg   %r14, %r13
    cmovg   %rax, %r14
    /* Stage 10: {0,4} -> r8,r12 */
    cmp     %r8, %r12
    cmovg   %r8, %rax
    cmovg   %r12, %r8
    cmovg   %rax, %r12
    /* Stage 11: {3,7} -> r11,r15 */
    cmp     %r11, %r15
    cmovg   %r11, %rax
    cmovg   %r15, %r11
    cmovg   %rax, %r15
    /* Stage 12: {1,5} -> r9,r13 */
    cmp     %r9, %r13
    cmovg   %r9, %rax
    cmovg   %r13, %r9
    cmovg   %rax, %r13
    /* Stage 13: {2,6} -> r10,r14 */
    cmp     %r10, %r14
    cmovg   %r10, %rax
    cmovg   %r14, %r10
    cmovg   %rax, %r14
    /* Stage 14: {1,4} -> r9,r12 */
    cmp     %r9, %r12
    cmovg   %r9, %rax
    cmovg   %r12, %r9
    cmovg   %rax, %r12
    /* Stage 15: {3,6} -> r11,r14 */
    cmp     %r11, %r14
    cmovg   %r11, %rax
    cmovg   %r14, %r11
    cmovg   %rax, %r14
    /* Stage 16: {2,4} -> r10,r12 */
    cmp     %r10, %r12
    cmovg   %r10, %rax
    cmovg   %r12, %r10
    cmovg   %rax, %r12
    /* Stage 17: {3,5} -> r11,r13 */
    cmp     %r11, %r13
    cmovg   %r11, %rax
    cmovg   %r13, %r11
    cmovg   %rax, %r13
    /* Stage 18: {3,4} -> r11,r12 */
    cmp     %r11, %r12
    cmovg   %r11, %rax
    cmovg   %r12, %r11
    cmovg   %rax, %r12

    /* Store back */
    mov     %r8, (%rsi)
    mov     %r9, 8(%rsi)
    mov     %r10, 16(%rsi)
    mov     %r11, 24(%rsi)
    mov     %r12, 32(%rsi)
    mov     %r13, 40(%rsi)
    mov     %r14, 48(%rsi)
    mov     %r15, 56(%rsi)

    /* Next chunk */
    add     $64, %rsi
    sub     $8, %rbx
    jnz     .Louter

.Ldone:
    ret
.size sort8, .-sort8
