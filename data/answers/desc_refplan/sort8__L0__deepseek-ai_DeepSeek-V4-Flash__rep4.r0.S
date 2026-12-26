    .text
    .globl sort8

sort8:
    # rdi = n, rsi = a
    pushq   %rbx
    pushq   %rbp

    # rdi = n / 8  (number of groups)
    shrq    $3, %rdi

.Lgroup_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load 8 elements into registers
    movq     0(%rsi), %rax   # v[0]
    movq     8(%rsi), %rcx   # v[1]
    movq    16(%rsi), %rdx   # v[2]
    movq    24(%rsi), %r8    # v[3]
    movq    32(%rsi), %r9    # v[4]
    movq    40(%rsi), %r10   # v[5]
    movq    48(%rsi), %r11   # v[6]
    movq    56(%rsi), %rbx   # v[7]

    # --- Compare-exchange network (19 steps) ---
    # (0,1)
    movq    %rax, %rbp
    cmpq    %rcx, %rax
    cmovgq  %rcx, %rax
    cmovgq  %rbp, %rcx

    # (2,3)
    movq    %rdx, %rbp
    cmpq    %r8, %rdx
    cmovgq  %r8, %rdx
    cmovgq  %rbp, %r8

    # (4,5)
    movq    %r9, %rbp
    cmpq    %r10, %r9
    cmovgq  %r10, %r9
    cmovgq  %rbp, %r10

    # (6,7)
    movq    %r11, %rbp
    cmpq    %rbx, %r11
    cmovgq  %rbx, %r11
    cmovgq  %rbp, %rbx

    # (0,2)
    movq    %rax, %rbp
    cmpq    %rdx, %rax
    cmovgq  %rdx, %rax
    cmovgq  %rbp, %rdx

    # (1,3)
    movq    %rcx, %rbp
    cmpq    %r8, %rcx
    cmovgq  %r8, %rcx
    cmovgq  %rbp, %r8

    # (4,6)
    movq    %r9, %rbp
    cmpq    %r11, %r9
    cmovgq  %r11, %r9
    cmovgq  %rbp, %r11

    # (5,7)
    movq    %r10, %rbp
    cmpq    %rbx, %r10
    cmovgq  %rbx, %r10
    cmovgq  %rbp, %rbx

    # (1,2)
    movq    %rcx, %rbp
    cmpq    %rdx, %rcx
    cmovgq  %rdx, %rcx
    cmovgq  %rbp, %rdx

    # (5,6)
    movq    %r10, %rbp
    cmpq    %r11, %r10
    cmovgq  %r11, %r10
    cmovgq  %rbp, %r11

    # (0,4)
    movq    %rax, %rbp
    cmpq    %r9, %rax
    cmovgq  %r9, %rax
    cmovgq  %rbp, %r9

    # (3,7)
    movq    %r8, %rbp
    cmpq    %rbx, %r8
    cmovgq  %rbx, %r8
    cmovgq  %rbp, %rbx

    # (1,5)
    movq    %rcx, %rbp
    cmpq    %r10, %rcx
    cmovgq  %r10, %rcx
    cmovgq  %rbp, %r10

    # (2,6)
    movq    %rdx, %rbp
    cmpq    %r11, %rdx
    cmovgq  %r11, %rdx
    cmovgq  %rbp, %r11

    # (1,4)
    movq    %rcx, %rbp
    cmpq    %r9, %rcx
    cmovgq  %r9, %rcx
    cmovgq  %rbp, %r9

    # (3,6)
    movq    %r8, %rbp
    cmpq    %r11, %r8
    cmovgq  %r11, %r8
    cmovgq  %rbp, %r11

    # (2,4)
    movq    %rdx, %rbp
    cmpq    %r9, %rdx
    cmovgq  %r9, %rdx
    cmovgq  %rbp, %r9

    # (3,5)
    movq    %r8, %rbp
    cmpq    %r10, %r8
    cmovgq  %r10, %r8
    cmovgq  %rbp, %r10

    # (3,4)
    movq    %r8, %rbp
    cmpq    %r9, %r8
    cmovgq  %r9, %r8
    cmovgq  %rbp, %r9

    # Store back
    movq    %rax,  0(%rsi)
    movq    %rcx,  8(%rsi)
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
