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
    /*
     * Register usage:
     * rdi = n (count) - argument
     * rsi = a (input array pointer) - argument
     * rdx = counts (output array pointer) - argument
     *
     * We'll use:
     * r12 = pointer into a
     * r13 = pointer into counts
     * r14 = remaining element count
     * rax = current value being popcounted
     * rcx = temporary for popcount computation
     */

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Set up registers */
    movq    %rsi, %r12      /* r12 = a */
    movq    %rdx, %r13      /* r13 = counts */
    movq    %rdi, %r14      /* r14 = n */

.popcount_loop:
    testq   %r14, %r14
    jle     .popcount_done

    /* Load 64-bit value from r12 (a[i]) */
    movq    (%r12), %rax

    /*
     * Compute popcount of rax using bit manipulation:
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
    movq    %rax, (%r13)

    /* Advance pointers and decrement counter */
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14

    jmp     .popcount_loop

.popcount_done:
    /* Restore callee-saved registers */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size popcount, .-popcount
