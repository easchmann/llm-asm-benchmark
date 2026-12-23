/* sort8: sorts each group of 8 long integers in place */
    .text
    .globl sort8
    .type sort8, @function

/* Macro: compare and swap if *a > *b */
.macro CSWAP rA, rB
    cmpq \rB, \rA
    jle 1f
    xchgq \rB, \rA
1:
.endm

sort8:
    /* Save callee-saved registers we use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* args: rdi = a, rsi = n */
    movq %rdi, %rbx          /* rbx = a */
    movq %rsi, %r12          /* r12 = n */
    movq %r12, %r14
    shrq $3, %r14            /* r14 = n / 8 (number of groups) */
    xorl %r15d, %r15d        /* r15 = group index = 0 */
    xorq %r13, %r13          /* r13 = byte offset from a = 0 */

.Lloop:
    cmpq %r14, %r15
    jge .Ldone

    /* address of current group: rbx + r13 */
    leaq (%rbx,%r13), %rax

    /* Load 8 longs (64-bit) */
    movq 0(%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %rcx
    movq 40(%rax), %rdx
    movq 48(%rax), %rsi
    movq 56(%rax), %rdi

    /* Simple double‑loop sorting of 8 values (28 compare‑swaps) */
    /* index 0 with 1..7 */
    CSWAP %r8, %r9
    CSWAP %r8, %r10
    CSWAP %r8, %r11
    CSWAP %r8, %rcx
    CSWAP %r8, %rdx
    CSWAP %r8, %rsi
    CSWAP %r8, %rdi
    /* index 1 with 2..7 */
    CSWAP %r9, %r10
    CSWAP %r9, %r11
    CSWAP %r9, %rcx
    CSWAP %r9, %rdx
    CSWAP %r9, %rsi
    CSWAP %r9, %rdi
    /* index 2 with 3..7 */
    CSWAP %r10, %r11
    CSWAP %r10, %rcx
    CSWAP %r10, %rdx
    CSWAP %r10, %rsi
    CSWAP %r10, %rdi
    /* index 3 with 4..7 */
    CSWAP %r11, %rcx
    CSWAP %r11, %rdx
    CSWAP %r11, %rsi
    CSWAP %r11, %rdi
    /* index 4 with 5..7 */
    CSWAP %rcx, %rdx
    CSWAP %rcx, %rsi
    CSWAP %rcx, %rdi
    /* index 5 with 6..7 */
    CSWAP %rdx, %rsi
    CSWAP %rdx, %rdi
    /* index 6 with 7 */
    CSWAP %rsi, %rdi

    /* Store sorted values back */
    movq %r8, 0(%rax)
    movq %r9, 8(%rax)
    movq %r10, 16(%rax)
    movq %r11, 24(%rax)
    movq %rcx, 32(%rax)
    movq %rdx, 40(%rax)
    movq %rsi, 48(%rax)
    movq %rdi, 56(%rax)

    /* advance to next group */
    addq $64, %r13          /* 8 * sizeof(long) = 64 bytes */
    incq %r15
    jmp .Lloop

.Ldone:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
