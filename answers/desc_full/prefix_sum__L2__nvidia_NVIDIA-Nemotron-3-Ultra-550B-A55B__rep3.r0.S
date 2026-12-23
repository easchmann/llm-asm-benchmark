/* prefix_sum.S - Inclusive prefix sum using AVX2 */
/* void prefix_sum(long n, const long *a, long *out) */

#include <linux/unistd.h>

.text
.global prefix_sum
.type prefix_sum, @function
.p2align 4

prefix_sum:
    /* Arguments:
     *   rdi = n (number of elements)
     *   rsi = a (input array)
     *   rdx = out (output array)
     */
    xor     rax, rax            // running sum = 0
    mov     r8, rdi             // save n
    and     r8, 3               // r8 = n % 4 (tail count)
    shr     rdi, 2              // rdi = n / 4 (number of 4-element chunks)
    mov     rcx, rdi            // loop counter
    test    rcx, rcx
    jz      .tail               // no full chunks

.p2align 4
.chunk_loop:
    /* Load 4 elements (256 bits) from a */
    vmovdqu ymm0, [rsi]

    /* Split into two 128-bit halves */
    vextracti128 xmm1, ymm0, 1  // xmm1 = high 128 bits (elements 2,3)
    /* xmm0 = low 128 bits (elements 0,1) already in ymm0's low half */

    /* Inclusive prefix sum on first pair (xmm0) */
    vpslldq xmm2, xmm0, 8       // shift left by 8 bytes: [0, a0]
    vpaddq  xmm0, xmm0, xmm2    // xmm0 = [a0, a0+a1]

    /* Inclusive prefix sum on second pair (xmm1) */
    vpslldq xmm3, xmm1, 8       // [0, a2]
    vpaddq  xmm1, xmm1, xmm3    // xmm1 = [a2, a2+a3]

    /* Add sum of first pair (a0+a1) to both elements of second pair */
    vpermq  xmm2, xmm0, 0x15    // broadcast xmm0[1] (a0+a1) to both lanes
    vpaddq  xmm1, xmm1, xmm2    // xmm1 = [a0+a1+a2, a0+a1+a2+a3]

    /* Add running sum (rax) to both halves */
    vpbroadcastq xmm2, rax      // broadcast running sum
    vpaddq  xmm0, xmm0, xmm2
    vpaddq  xmm1, xmm1, xmm2

    /* Combine halves back into ymm0 and store */
    vinserti128 ymm0, ymm0, xmm0, 0
    vinserti128 ymm0, ymm0, xmm1, 1
    vmovdqu [rdx], ymm0

    /* Update running sum to last element of this chunk (xmm1[1]) */
    vpextrq rax, xmm1, 1

    /* Advance pointers and loop */
    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .chunk_loop

.tail:
    /* Process remaining 0-3 elements */
    test    r8, r8
    jz      .done

.tail_loop:
    mov     r9, [rsi]
    add     r9, rax
    mov     [rdx], r9
    mov     rax, r9
    add     rsi, 8
    add     rdx, 8
    dec     r8
    jnz     .tail_loop

.done:
    ret

.size prefix_sum, .-prefix_sum
