/* sort8.S
 * void sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 elements of a[] into ascending order.
 * n is a positive multiple of 8.
 *
 * SysV AMD64 ABI:
 *   rdi = n
 *   rsi = a
 */

.macro CSWAP x, y
    mov \x, %rax
    mov \y, %rcx
    cmp %rcx, %rax      /* flags = rax - rcx = x - y */
    cmovg %rcx, \x       /* if x > y: x = y (min) */
    cmovg %rax, \y       /* if x > y: y = x (max) */
.endm

    .text
    .globl sort8
    .type sort8,@function
sort8:
    push %r12
    push %r13
    push %r14
    push %r15

.Lloop:
    test %rdi, %rdi
    jle  .Ldone

    mov   (%rsi), %r8
    mov  8(%rsi), %r9
    mov 16(%rsi), %r10
    mov 24(%rsi), %r11
    mov 32(%rsi), %r12
    mov 40(%rsi), %r13
    mov 48(%rsi), %r14
    mov 56(%rsi), %r15

    /* 19-comparator optimal sorting network for 8 elements */

    /* stage 1 */
    CSWAP %r8,  %r9
    CSWAP %r10, %r11
    CSWAP %r12, %r13
    CSWAP %r14, %r15

    /* stage 2 */
    CSWAP %r8,  %r10
    CSWAP %r9,  %r11
    CSWAP %r12, %r14
    CSWAP %r13, %r15

    /* stage 3 */
    CSWAP %r9,  %r10
    CSWAP %r13, %r14
    CSWAP %r8,  %r12
    CSWAP %r11, %r15

    /* stage 4 */
    CSWAP %r9,  %r13
    CSWAP %r10, %r14

    /* stage 5 */
    CSWAP %r9,  %r12
    CSWAP %r11, %r14

    /* stage 6 */
    CSWAP %r10, %r12
    CSWAP %r11, %r13

    /* stage 7 */
    CSWAP %r11, %r12

    mov %r8,   (%rsi)
    mov %r9,  8(%rsi)
    mov %r10, 16(%rsi)
    mov %r11, 24(%rsi)
    mov %r12, 32(%rsi)
    mov %r13, 40(%rsi)
    mov %r14, 48(%rsi)
    mov %r15, 56(%rsi)

    add $64, %rsi
    sub $8,  %rdi
    jmp .Lloop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

    .size sort8, .-sort8
