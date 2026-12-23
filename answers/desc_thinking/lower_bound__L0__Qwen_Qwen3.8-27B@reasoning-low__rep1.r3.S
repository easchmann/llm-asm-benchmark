    .text
    .globl lower_bound

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8,  %rbx

    xorq %rdi, %rdi

.Louter:
    cmpq %r14, %rdi
    jge  .Ldone

    xorq %r10, %r10
    movq %r12, %r11
    movq (%r15, %rdi, 8), %rsi

.Linner:
    cmpq %r11, %r10
    jge  .Lstore

    movq %r11, %rax
    subq %r10, %rax
    shrq $1, %rax
    addq %r10, %rax

    movq (%r13, %rax, 8), %r8
    cmpq %rsi, %r8
    setl %al
    jz   .Lgo_left

    leaq 1(%rax), %r10
    jmp  .Linner

.Lgo_left:
    movq %rax, %r11
    jmp  .Linner

.Lstore:
    movq %r10, (%rbx, %rdi, 8)
    incq %rdi
    jmp  .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
