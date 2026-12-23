    .text
    .globl sort8
sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx
    shrq $3, %rcx          # rcx = n / 8

.Lblock_loop:
    # Load 8 elements
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Comparator 0: (0,1)
    movq %r8, %rax
    cmpq %r9, %r8
    cmovgq %r9, %r8
    cmovgq %rax, %r9

    # Comparator 1: (2,3)
    movq %r10, %rax
    cmpq %r11, %r10
    cmovgq %r11, %r10
    cmovgq %rax, %r11

    # Comparator 2: (4,5)
    movq %r12, %rax
    cmpq %r13, %r12
    cmovgq %r13, %r12
    cmovgq %rax, %r13

    # Comparator 3: (6,7)
    movq %r14, %rax
    cmpq %r15, %r14
    cmovgq %r15, %r14
    cmovgq %rax, %r15

    # Comparator 4: (0,2)
    movq %r8, %rax
    cmpq %r10, %r8
    cmovgq %r10, %r8
    cmovgq %rax, %r10

    # Comparator 5: (1,3)
    movq %r9, %rax
    cmpq %r11, %r9
    cmovgq %r11, %r9
    cmovgq %rax, %r11

    # Comparator 6: (4,6)
    movq %r12, %rax
    cmpq %r14, %r12
    cmovgq %r14, %r12
    cmovgq %rax, %r14

    # Comparator 7: (5,7)
    movq %r13, %rax
    cmpq %r15, %r13
    cmovgq %r15, %r13
    cmovgq %rax, %r15

    # Comparator 8: (1,2)
    movq %r9, %rax
    cmpq %r10, %r9
    cmovgq %r10, %r9
    cmovgq %rax, %r10

    # Comparator 9: (5,6)
    movq %r13, %rax
    cmpq %r14, %r13
    cmovgq %r14, %r13
    cmovgq %rax, %r14

    # Comparator 10: (0,4)
    movq %r8, %rax
    cmpq %r12, %r8
    cmovgq %r12, %r8
    cmovgq %rax, %r12

    # Comparator 11: (3,7)
    movq %r11, %rax
    cmpq %r15, %r11
    cmovgq %r15, %r11
    cmovgq %rax, %r15

    # Comparator 12: (1,5)
    movq %r9, %rax
    cmpq %r13, %r9
    cmovgq %r13, %r9
    cmovgq %rax, %r13

    # Comparator 13: (2,6)
    movq %r10, %rax
    cmpq %r14, %r10
    cmovgq %r14, %r10
    cmovgq %rax, %r14

    # Comparator 14: (1,4)
    movq %r9, %rax
    cmpq %r12, %r9
    cmovgq %r12, %r9
    cmovgq %rax, %r12

    # Comparator 15: (3,6)
    movq %r11, %rax
    cmpq %r14, %r11
    cmovgq %r14, %r11
    cmovgq %rax, %r14

    # Comparator 16: (2,4)
    movq %r10, %rax
    cmpq %r12, %r10
    cmovgq %r12, %r10
    cmovgq %rax, %r12

    # Comparator 17: (3,5)
    movq %r11, %rax
    cmpq %r13, %r11
    cmovgq %r13, %r11
    cmovgq %rax, %r13

    # Comparator 18: (3,4)
    movq %r11, %rax
    cmpq %r12, %r11
    cmovgq %r12, %r11
    cmovgq %rax, %r12

    # Store back
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    decq %rcx
    jne .Lblock_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
