    .text
    .globl sort8
    .type sort8, @function

// Macro to compare and swap two 64-bit registers if first > second (signed).
.macro cmp_swap x, y
    cmpq %\y, %\x
    jle 1f
    xchgq %\x, %\y
1:
.endm

sort8:
    pushq %rbx
    movq %rsi, %r8
    leaq (%rsi,%rdi,8), %r9
.Lloop:
    cmpq %r9, %r8
    jge .Ldone
    movq 0(%r8), %r10
    movq 8(%r8), %r11
    movq 16(%r8), %r12
    movq 24(%r8), %r13
    movq 32(%r8), %r14
    movq 40(%r8), %r15
    movq 48(%r8), %rax
    movq 56(%r8), %rbx

    // Sorting network for 8 elements (20 comparators)
    cmp_swap r10, r11
    cmp_swap r12, r13
    cmp_swap r14, r15
    cmp_swap rax, rbx

    cmp_swap r10, r12
    cmp_swap r11, r13
    cmp_swap r14, rax
    cmp_swap r15, rbx

    cmp_swap r11, r12
    cmp_swap r15, rax

    cmp_swap r10, r14
    cmp_swap r11, r15
    cmp_swap r12, rax
    cmp_swap r13, rbx

    cmp_swap r12, r14
    cmp_swap r13, r15

    cmp_swap r11, r12
    cmp_swap r13, r14
    cmp_swap r15, rax

    cmp_swap r12, r13

    movq %r10, 0(%r8)
    movq %r11, 8(%r8)
    movq %r12, 16(%r8)
    movq %r13, 24(%r8)
    movq %r14, 32(%r8)
    movq %r15, 40(%r8)
    movq %rax, 48(%r8)
    movq %rbx, 56(%r8)

    addq $64, %r8
    jmp .Lloop
.Ldone:
    popq %rbx
    ret
    .size sort8, .-sort8
