/* sort8.S - Sort each group of 8 long integers in place.
 * Uses odd-even transposition sort (8 phases) on registers.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 */

.section .text
.globl sort8
.type sort8, @function

/* Macro: compare and swap two registers (signed 64-bit).
 * After: reg_a <= reg_b
 * Clobbers: %rax, flags
 */
.macro CMPSWAP a, b
    mov \a, %rax
    cmp \b, \a
    cmovg \b, \a
    cmovg %rax, \b
.endm

sort8:
    /* Callee-saved registers we use for data */
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rcx        /* rcx = n (number of elements) */
    test %rcx, %rcx
    jz 1f                 /* if n == 0, nothing to do */

    /* rsi = pointer to array a */
.loop:
    /* Load 8 elements into registers r8-r15 */
    mov (%rsi), %r8
    mov 8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    /* Odd-even transposition sort: 8 phases */
    /* Phase 0 (even) */
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15
    /* Phase 1 (odd) */
    CMPSWAP %r9, %r10
    CMPSWAP %r11, %r12
    CMPSWAP %r13, %r14
    /* Phase 2 (even) */
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15
    /* Phase 3 (odd) */
    CMPSWAP %r9, %r10
    CMPSWAP %r11, %r12
    CMPSWAP %r13, %r14
    /* Phase 4 (even) */
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15
    /* Phase 5 (odd) */
    CMPSWAP %r9, %r10
    CMPSWAP %r11, %r12
    CMPSWAP %r13, %r14
    /* Phase 6 (even) */
    CMPSWAP %r8, %r9
    CMPSWAP %r10, %r11
    CMPSWAP %r12, %r13
    CMPSWAP %r14, %r15
    /* Phase 7 (odd) */
    CMPSWAP %r9, %r10
    CMPSWAP %r11, %r12
    CMPSWAP %r13, %r14

    /* Store sorted elements back */
    mov %r8, (%rsi)
    mov %r9, 8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi         /* advance to next group (8 * 8 bytes) */
    sub $8, %rcx          /* decrement element count by 8 */
    jnz .loop

1:
    /* Restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.size sort8, .-sort8
