/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * For each element of a (n elements of 64-bit unsigned integers),
 * count the number of set bits and store the result in counts.
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    /*
     * Load the masks used in the shift-and-add popcount algorithm.
     * We use r8, r9, r10, r11 as callee-saved... wait, no, they are
     * caller-saved in System V x86-64. Let me check:
     * Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11
     * Callee-saved: rbp, rbx, r12-r15
     *
     * So r8-r11 are caller-saved, meaning we can use them freely
     * without saving/restoring.
     *
     * The algorithm:
     * 1. v -= (v >> 1) & 0x5555555555555555
     * 2. v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
     * 3. v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
     * 4. v = (v * 0x0101010101010101) >> 56
     */

    /* Load the four constants */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    /* Load the current element from a */
    movq (%rsi), %rax

    /* Step 1: rax -= (rax >> 1) & mask1 */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* Step 2: rax = (rax & mask2) + ((rax >> 2) & mask2) */
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    /* Step 3: rax = (rax + (rax >> 4)) & mask3 */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* Step 4: rax = (rax * multiplier) >> 56 */
    mulq %r11
    shrq $56, %rax

    /* Store the result to counts */
    movq %rax, (%rdx)

    /* Advance pointers and decrement counter */
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi

    /* Check if there are more elements */
    jnz .Lloop

    ret

    .size popcount, .-popcount
