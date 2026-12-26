/* sort8.s - x86-64 implementation of the sorting network for 8 elements.
 *
 * void sort8(long n, long *a)
 * n is a positive multiple of 8.
 * a is sorted in place using the fixed 19-comparator network.
 */
.section .text
.globl sort8
.type sort8, @function
sort8:
    pushq   %rbp            # save callee-saved registers
    pushq   %rbx

    shrq    $3, %rdi        # rdi = number of groups (n / 8)
    testq   %rdi, %rdi
    jz      .Ldone          # should not happen (n >= 8), but safe

.Lgroup_loop:
    /* Load 8 elements from memory into registers:
     *  0 -> %rax, 1 -> %rcx, 2 -> %rdx, 3 -> %r8,
     *  4 -> %r9, 5 -> %r10, 6 -> %r11, 7 -> %rbx
     */
    movq    (%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    /* Comparator network: 19 compare-exchange steps.
     * Each step: if (reg_lo > reg_hi) swap(reg_lo, reg_hi)
     * Implemented with a temporary register (%rbp) and two conditional moves.
     * Comparison is done as cmpq %hi, %lo  (i.e., lo - hi) so that
     * the "greater" condition (cmovg) triggers when lo > hi.
     */

    /* Step 0: (0,1) */
    movq    %rax, %rbp
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rbp, %rcx

    /* Step 1: (2,3) */
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8

    /* Step 2: (4,5) */
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rbp, %r10

    /* Step 3: (6,7) */
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    /* Step 4: (0,2) */
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx

    /* Step 5: (1,3) */
    movq    %rcx, %rbp
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %rbp, %r8

    /* Step 6: (4,6) */
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rbp, %r11

    /* Step 7: (5,7) */
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    /* Step 8: (1,2) */
    movq    %rcx, %rbp
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %rbp, %rdx

    /* Step 9: (5,6) */
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    /* Step 10: (0,4) */
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovg   %r9, %rax
    cmovg   %rbp, %r9

    /* Step 11: (3,7) */
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    /* Step 12: (1,5) */
    movq    %rcx, %rbp
    cmpq    %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %rbp, %r10

    /* Step 13: (2,6) */
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11

    /* Step 14: (1,4) */
    movq    %rcx, %rbp
    cmpq    %r9, %rcx
    cmovg   %r9, %rcx
    cmovg   %rbp, %r9

    /* Step 15: (3,6) */
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    /* Step 16: (2,4) */
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9

    /* Step 17: (3,5) */
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    /* Step 18: (3,4) */
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rbp, %r9

    /* Store sorted registers back to memory */
    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8, 24(%rsi)
    movq    %r9, 32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi       # advance to next group
    decq    %rdi
    jnz     .Lgroup_loop

.Ldone:
    popq    %rbx
    popq    %rbp
    ret
.size sort8, .-sort8
