.globl sort8
.type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11
    sarq    $3, %r11
    testq   %r11, %r11
    je      .Ldone

.Lloop:
    # Load 8 elements
    movq    0(%rsi),  %rdi
    movq    8(%rsi),  %rdx
    movq    16(%rsi), %rcx
    movq    24(%rsi), %rax
    movq    32(%rsi), %rbx
    movq    40(%rsi), %r12
    movq    48(%rsi), %r13
    movq    56(%rsi), %r14

    # Sorting network for 8 elements (19 comparators)
    # Mapping: 0=rdi 1=rdx 2=rcx 3=rax 4=rbx 5=r12 6=r13 7=r14
    # Temp: r15

    # (0,1)
    movq    %rdi, %r15
    cmpq    %rdi, %rdx
    cmovl   %rdx, %rdi
    cmovl   %r15, %rdx

    # (2,3)
    movq    %rcx, %r15
    cmpq    %rcx, %rax
    cmovl   %rax, %rcx
    cmovl   %r15, %rax

    # (4,5)
    movq    %rbx, %r15
    cmpq    %rbx, %r12
    cmovl   %r12, %rbx
    cmovl   %r15, %r12

    # (6,7)
    movq    %r13, %r15
    cmpq    %r13, %r14
    cmovl   %r14, %r13
    cmovl   %r15, %r14

    # (0,2)
    movq    %rdi, %r15
    cmpq    %rdi, %rcx
    cmovl   %rcx, %rdi
    cmovl   %r15, %rcx

    # (1,3)
    movq    %rdx, %r15
    cmpq    %rdx, %rax
    cmovl   %rax, %rdx
    cmovl   %r15, %rax

    # (4,6)
    movq    %rbx, %r15
    cmpq    %rbx, %r13
    cmovl   %r13, %rbx
    cmovl   %r15, %r13

    # (5,7)
    movq    %r12, %r15
    cmpq    %r12, %r14
    cmovl   %r14, %r12
    cmovl   %r15, %r14

    # (0,4)
    movq    %rdi, %r15
    cmpq    %rdi, %rbx
    cmovl   %rbx, %rdi
    cmovl   %r15, %rbx

    # (1,5)
    movq    %rdx, %r15
    cmpq    %rdx, %r12
    cmovl   %r12, %rdx
    cmovl   %r15, %r12

    # (2,6)
    movq    %rcx, %r15
    cmpq    %rcx, %r13
    cmovl   %r13, %rcx
    cmovl   %r15, %r13

    # (3,7)
    movq    %rax, %r15
    cmpq    %rax, %r14
    cmovl   %r14, %rax
    cmovl   %r15, %r14

    # (2,4)
    movq    %rcx, %r15
    cmpq    %rcx, %rbx
    cmovl   %rbx, %rcx
    cmovl   %r15, %rbx

    # (3,5)
    movq    %rax, %r15
    cmpq    %rax, %r12
    cmovl   %r12, %rax
    cmovl   %r15, %r12

    # (1,4)
    movq    %rdx, %r15
    cmpq    %rdx, %rbx
    cmovl   %rbx, %rdx
    cmovl   %r15, %rbx

    # (3,6)
    movq    %rax, %r15
    cmpq    %rax, %r13
    cmovl   %r13, %rax
    cmovl   %r15, %r13

    # (1,2)
    movq    %rdx, %r15
    cmpq    %rdx, %rcx
    cmovl   %rcx, %rdx
    cmovl   %r15, %rcx

    # (3,4)
    movq    %rax, %r15
    cmpq    %rax, %rbx
    cmovl   %rbx, %rax
    cmovl   %r15, %rbx

    # (5,6)
    movq    %r12, %r15
    cmpq    %r12, %r13
    cmovl   %r13, %r12
    cmovl   %r15, %r13

    # Store 8 sorted elements
    movq    %rdi,  0(%rsi)
    movq    %rdx,  8(%rsi)
    movq    %rcx,  16(%rsi)
    movq    %rax,  24(%rsi)
    movq    %rbx,  32(%rsi)
    movq    %r12,  40(%rsi)
    movq    %r13,  48(%rsi)
    movq    %r14,  56(%rsi)

    addq    $64, %rsi
    decq    %r11
    jne     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size sort8, .-sort8
