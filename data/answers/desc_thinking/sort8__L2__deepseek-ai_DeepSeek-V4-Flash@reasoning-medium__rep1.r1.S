    .text
    .globl sort8
    .type sort8, @function

/* Compare-and-swap: if rA > rB, exchange them */
.macro CSWAP rA, rB
    cmpq \rB, \rA
    jle 1f
    xchgq \rB, \rA
1:
.endm

sort8:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* System V: rdi = n, rsi = a */
    movq %rdi, %r12          /* r12 = n */
    movq %rsi, %rbx          /* rbx = a */

    movq %r12, %r14
    shrq $3, %r14            /* r14 = n / 8 = number of groups */
    xorl %r15d, %r15d        /* group index = 0 */
    xorq %r13, %r13          /* byte offset from a = 0 */

.Lloop:
    cmpq %r14, %r15
    jge .Ldone

    /* rax = address of current group */
    leaq (%rbx,%r13), %rax

    /* Load 8 longs */
    movq 0(%rax), %r8
    movq 8(%rax), %r9
    movq 16(%rax), %r10
    movq 24(%rax), %r11
    movq 32(%rax), %rcx
    movq 40(%rax), %rdx
    movq 48(%rax), %rsi
    movq 56(%rax), %rdi

    /* Sort 8 values using compare-swaps */
    CSWAP %r8, %r9
    CSWAP %r8, %r10
    CSWAP %r8, %r11
    CSWAP %r8, %rcx
    CSWAP %r8, %rdx
    CSWAP %r8, %rsi
    CSWAP %r8, %rdi

    CSWAP %r9, %r10
    CSWAP %r9, %r11
    CSWAP %r9, %rcx
    CSWAP %r9, %rdx
    CSWAP %r9, %rsi
    CSWAP %r9, %rdi

    CSWAP %r10, %r11
    CSWAP %r10, %rcx
    CSWAP %r10, %rdx
    CSWAP %r10, %rsi
    CSWAP %r10, %rdi

    CSWAP %r11, %rcx
    CSWAP %r11, %rdx
    CSWAP %r11, %rsi
    CSWAP %r11, %rdi

    CSWAP %rcx, %rdx
    CSWAP %rcx, %rsi
    CSWAP %rcx, %rdi

    CSWAP %rdx, %rsi
    CSWAP %rdx, %rdi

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

    /* Advance to next group */
    addq $64, %r13
    incq %r15
    jmp .Lloop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
