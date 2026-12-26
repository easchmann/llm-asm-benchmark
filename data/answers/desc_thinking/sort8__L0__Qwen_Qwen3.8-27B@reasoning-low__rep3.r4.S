    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (%rsi, %rdi, 8), %r8    # end = a + n*8
    movq    %rsi, %r9                # ptr = a

.Lblock:
    movq    (%r9), %rax              # v[0]
    movq    8(%r9), %rbx             # v[1]
    movq    16(%r9), %rcx            # v[2]
    movq    24(%r9), %rdx            # v[3]
    movq    32(%r9), %r11            # v[4]
    movq    40(%r9), %r12            # v[5]
    movq    48(%r9), %r13            # v[6]
    movq    56(%r9), %r14            # v[7]

    # Op 0: (0,1)
    cmpq    %rbx, %rax
    movq    %rax, %r15
    cmovg   %rbx, %rax
    cmovge  %r15, %rbx

    # Op 1: (2,3)
    cmpq    %rdx, %rcx
    movq    %rcx, %r15
    cmovg   %rdx, %rcx
    cmovge  %r15, %rdx

    # Op 2: (4,5)
    cmpq    %r12, %r11
    movq    %r11, %r15
    cmovg   %r12, %r11
    cmovge  %r15, %r12

    # Op 3: (6,7)
    cmpq    %r14, %r13
    movq    %r13, %r15
    cmovg   %r14, %r13
    cmovge  %r15, %r14

    # Op 4: (0,2)
    cmpq    %rcx, %rax
    movq    %rax, %r15
    cmovg   %rcx, %rax
    cmovge  %r15, %rcx

    # Op 5: (1,3)
    cmpq    %rdx, %rbx
    movq    %rbx, %r15
    cmovg   %rdx, %rbx
    cmovge  %r15, %rdx

    # Op 6: (4,6)
    cmpq    %r13, %r11
    movq    %r11, %r15
    cmovg   %r13, %r11
    cmovge  %r15, %r13

    # Op 7: (5,7)
    cmpq    %r14, %r12
    movq    %r12, %r15
    cmovg   %r14, %r12
    cmovge  %r15, %r14

    # Op 8: (1,2)
    cmpq    %rcx, %rbx
    movq    %rbx, %r15
    cmovg   %rcx, %rbx
    cmovge  %r15, %rcx

    # Op 9: (5,6)
    cmpq    %r13, %r12
    movq    %r12, %r15
    cmovg   %r13, %r12
    cmovge  %r15, %r13

    # Op 10: (0,4)
    cmpq    %r11, %rax
    movq    %rax, %r15
    cmovg   %r11, %rax
    cmovge  %r15, %r11

    # Op 11: (3,7)
    cmpq    %r14, %rdx
    movq    %rdx, %r15
    cmovg   %r14, %rdx
    cmovge  %r15, %r14

    # Op 12: (1,5)
    cmpq    %r12, %rbx
    movq    %rbx, %r15
    cmovg   %r12, %rbx
    cmovge  %r15, %r12

    # Op 13: (2,6)
    cmpq    %r13, %rcx
    movq    %rcx, %r15
    cmovg   %r13, %rcx
    cmovge  %r15, %r13

    # Op 14: (1,4)
    cmpq    %r11, %rbx
    movq    %rbx, %r15
    cmovg   %r11, %rbx
    cmovge  %r15, %r11

    # Op 15: (3,6)
    cmpq    %r13, %rdx
    movq    %rdx, %r15
    cmovg   %r13, %rdx
    cmovge  %r15, %r13

    # Op 16: (2,4)
    cmpq    %r11, %rcx
    movq    %rcx, %r15
    cmovg   %r11, %rcx
    cmovge  %r15, %r11

    # Op 17: (3,5)
    cmpq    %r12, %rdx
    movq    %rdx, %r15
    cmovg   %r12, %rdx
    cmovge  %r15, %r12

    # Op 18: (3,4)
    cmpq    %r11, %rdx
    movq    %rdx, %r15
    cmovg   %r11, %rdx
    cmovge  %r15, %r11

    # Store back
    movq    %rax, (%r9)
    movq    %rbx, 8(%r9)
    movq    %rcx, 16(%r9)
    movq    %rdx, 24(%r9)
    movq    %r11, 32(%r9)
    movq    %r12, 40(%r9)
    movq    %r13, 48(%r9)
    movq    %r14, 56(%r9)

    addq    $64, %r9
    cmpq    %r8, %r9
    jne     .Lblock

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
