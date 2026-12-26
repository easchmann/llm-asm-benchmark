    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pushq  %rbp
    movq   %rsp, %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14

    movq   %rdi, %r12
    movq   %rsi, %r13
    movq   %rdx, %r14
    xorq   %rax, %rax
    xorq   %rbx, %rbx

.Lloop:
    leaq   4(%rbx), %rcx
    cmpq   %r12, %rcx
    ja     .Ltail

    movq   (%r13, %rbx, 8), %r8
    movq   8(%r13, %rbx, 8), %r9
    movq   16(%r13, %rbx, 8), %r10
    movq   24(%r13, %rbx, 8), %r11

    addq   %r8, %rax
    movq   %rax, (%r14, %rbx, 8)
    addq   %r9, %rax
    movq   %rax, 8(%r14, %rbx, 8)
    addq   %r10, %rax
    movq   %rax, 16(%r14, %rbx, 8)
    addq   %r11, %rax
    movq   %rax, 24(%r14, %rbx, 8)

    addq   $4, %rbx
    jmp    .Lloop

.Ltail:
    cmpq   %r12, %rbx
    je     .Ldone

    movq   (%r13, %rbx, 8), %r8
    addq   %r8, %rax
    movq   %rax, (%r14, %rbx, 8)
    incq   %rbx

    cmpq   %r12, %rbx
    je     .Ldone

    movq   (%r13, %rbx, 8), %r8
    addq   %r8, %rax
    movq   %rax, (%r14, %rbx, 8)
    incq   %rbx

    cmpq   %r12, %rbx
    je     .Ldone

    movq   (%r13, %rbx, 8), %r8
    addq   %r8, %rax
    movq   %rax, (%r14, %rbx, 8)

.Ldone:
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size prefix_sum, . - prefix_sum
