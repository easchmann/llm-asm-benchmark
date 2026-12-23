    .text
    .globl sort8

sort8:
    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %rdi          # group count = n / 8
    shrq    $3, %rdi

.Lgroup_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load 8 elements
    movq    0(%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    # NET step: (0,1)
    movq    %rax, %rbp
    cmpq    %rcx, %rax
    cmovg   %rcx, %rax
    cmovg   %rbp, %rcx

    # NET step: (2,3)
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovg   %r8, %rdx
    cmovg   %rbp, %r8

    # NET step: (4,5)
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovg   %r10, %r9
    cmovg   %rbp, %r10

    # NET step: (6,7)
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovg   %rbx, %r11
    cmovg   %rbp, %rbx

    # NET step: (0,2)
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovg   %rdx, %rax
    cmovg   %rbp, %rdx

    # NET step: (1,3)
    movq    %rcx, %rbp
    cmpq    %r8, %rcx
    cmovg   %r8, %rcx
    cmovg   %rbp, %r8

    # NET step: (4,6)
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovg   %r11, %r9
    cmovg   %rbp, %r11

    # NET step: (5,7)
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovg   %rbx, %r10
    cmovg   %rbp, %rbx

    # NET step: (1,2)
    movq    %rcx, %rbp
    cmpq    %rdx, %rcx
    cmovg   %rdx, %rcx
    cmovg   %rbp, %rdx

    # NET step: (5,6)
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovg   %r11, %r10
    cmovg   %rbp, %r11

    # NET step: (0,4)
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovg   %r9, %rax
    cmovg   %rbp, %r9

    # NET step: (3,7)
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovg   %rbx, %r8
    cmovg   %rbp, %rbx

    # NET step: (1,5)
    movq    %rcx, %rbp
    cmpq    %r10, %rcx
    cmovg   %r10, %rcx
    cmovg   %rbp, %r10

    # NET step: (2,6)
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovg   %r11, %rdx
    cmovg   %rbp, %r11

    # NET step: (1,4)
    movq    %rcx, %rbp
    cmpq    %r9, %rcx
    cmovg   %r9, %rcx
    cmovg   %rbp, %r9

    # NET step: (3,6)
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovg   %r11, %r8
    cmovg   %rbp, %r11

    # NET step: (2,4)
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovg   %r9, %rdx
    cmovg   %rbp, %r9

    # NET step: (3,5)
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovg   %r10, %r8
    cmovg   %rbp, %r10

    # NET step: (3,4)
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovg   %r9, %r8
    cmovg   %rbp, %r9

    # Store back
    movq    %rax, 0(%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8,  24(%rsi)
    movq    %r9,  32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %rbx, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jmp     .Lgroup_loop

.Ldone:
    popq    %rbp
    popq    %rbx
    ret
