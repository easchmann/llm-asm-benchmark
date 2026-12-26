/*
 * popcount(long n, const unsigned long *a, long *counts)
 * 
 * Counts the number of set bits in each 64-bit element of array a
 * and stores the count in the corresponding position of counts.
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 */

    .section .text
    .globl popcount
    .type popcount, @function

popcount:
    /* Save callee-saved registers we will use */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r14  /* We'll use r14 for something, let's be careful */
    
    /* Actually, let me reconsider. Let's just save what we need. */
    /* Let me restart with a cleaner approach. */

    /* Restore the stack and do it properly */
    popq    %r14
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp

    /* Let me write this cleanly from scratch */
    
    /* 
     * We need to process n elements.
     * For each element:
     *   - Load 64-bit value from a[i]
     *   - Count popcount
     *   - Store result in counts[i]
     *
     * We can use the _mm_popcnt_u64 intrinsic equivalent:
     *   - Multiply by 0x0001010101010101 to get per-byte popcount... 
     *     Actually, the standard way is:
     *     Use the BMI2 POPCNT instruction if available, but the problem
     *     says we can use SSE2, AVX, AVX2. POPCNT is not explicitly listed.
     *     
     * Wait, the problem says "You may use SSE2, AVX and AVX2 instructions."
     * POPCNT is a separate instruction (BMI). Let me think about whether
     * we should use it or not.
     *
     * Actually, POPCNT is a baseline instruction that's very common. But to be
     * safe and stick to what's allowed, let me implement popcount using
     * bit manipulation instructions that are part of the general x86-64 ISA
     * (which is allowed since we're targeting x86-64 Linux).
     *
     * Actually, re-reading: "You may use SSE2, AVX and AVX2 instructions." This
     * seems to restrict what *vector* instructions we can use. The general
     * integer instructions should be fine. POPCNT is a general integer instruction.
     *
     * However, to be conservative, let me implement popcount manually using
     * bit manipulation:
     *
     * n = n - ((n >> 1) & 0x5555555555555555)
     * n = (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333)
     * n = (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F
     * n = (n * 0x0101010101010101) >> 56
     *
     * This is the classic bit-twiddling popcount.
     */

    /* Let me just write it properly now */

    /* 
     * Register usage:
     * rdi = n (count)
     * rsi = a (input array pointer)
     * rdx = counts (output array pointer)
     *
     * We'll use:
     * rcx = loop counter / remaining elements
     * rax = current value being popcounted
     * rbx = pointer into a
     * r12 = pointer into counts
     */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* rbx = a, r12 = counts, r13 = n */
    movq    %rsi, %rbx
    movq    %rdx, %r12
    movq    %rdi, %r13

    /* Loop while r13 > 0 */
.popcount_loop:
    testq   %r13, %r13
    jle     .popcount_done

    /* Load 64-bit value from rbx (a[i]) */
    movq    (%rbx), %rax

    /* 
     * Compute popcount of rax:
     * 
     * Step 1: n = n - ((n >> 1) & 0x5555555555555555)
     */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax

    /* Step 2: n = (n & 0x3333333333333333) + ((n >> 2) & 0x3333333333333333) */
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    andq    $0x3333333333333333, %rax
    addq    %rcx, %rax

    /* Step 3: n = (n + (n >> 4)) & 0x0F0F0F0F0F0F0F0F */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    /* Step 4: n = (n * 0x0101010101010101) >> 56 */
    movq    $0x0101010101010101, %rcx
    mulq    %rcx
    /* Result is in rdx:rax, we want the high 8 bits */
    movq    %rdx, %rax
    shrq    $56, %rax

    /* Store result in counts[i] */
    movq    %rax, (%r12)

    /* Advance pointers and decrement counter */
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r13

    jmp     .popcount_loop

.popcount_done:
    /* Restore callee-saved registers */
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size popcount, .-popcount
