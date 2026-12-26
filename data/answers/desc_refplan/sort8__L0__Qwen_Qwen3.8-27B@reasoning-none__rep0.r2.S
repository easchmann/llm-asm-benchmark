    .text
    .globl sort8

sort8:
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8

    # Save callee-saved registers we'll use
    pushq %rbp

    # Set up: rsi = pointer to current group, r12 = number of groups remaining
    movq %rdi, %r12
    shrq $3, %r12            # number of 8-element groups

.Lgroup_loop:
    testq %r12, %r12
    je .Lall_done

    # Load 8 elements from current group (pointed to by rsi)
    # Element 0 -> r13, Element 1 -> r14, Element 2 -> r15
    # Element 3 -> r8,  Element 4 -> r9,  Element 5 -> r10
    # Element 6 -> r11, Element 7 -> rbp
    movq 0*8(%rsi), %r13
    movq 1*8(%rsi), %r14
    movq 2*8(%rsi), %r15
    movq 3*8(%rsi), %r8
    movq 4*8(%rsi), %r9
    movq 5*8(%rsi), %r10
    movq 6*8(%rsi), %r11
    movq 7*8(%rsi), %rbp

    # Compare-exchange network, 19 steps
    # Pattern for (i, j) where reg_i and reg_j hold values:
    #   movq reg_i, %rax
    #   cmpq reg_j, reg_i
    #   cmovg reg_j, reg_i
    #   cmovg %rax, reg_j

    # Step 1: (0,1) -> r13, r14
    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Step 2: (2,3) -> r15, r8
    movq %r15, %rax
    cmpq %r8, %r15
    cmovg %r8, %r15
    cmovg %rax, %r8

    # Step 3: (4,5) -> r9, r10
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    # Step 4: (6,7) -> r11, rbp
    movq %r11, %rax
    cmpq %rbp, %r11
    cmovg %rbp, %r11
    cmovg %rax, %rbp

    # Step 5: (0,2) -> r13, r15
    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Step 6: (1,3) -> r14, r8
    movq %r14, %rax
    cmpq %r8, %r14
    cmovg %r8, %r14
    cmovg %rax, %r8

    # Step 7: (4,6) -> r9, r11
    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    # Step 8: (5,7) -> r10, rbp
    movq %r10, %rax
    cmpq %rbp, %r10
    cmovg %rbp, %r10
    cmovg %rax, %rbp

    # Step 9: (1,2) -> r14, r15
    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Step 10: (5,6) -> r10, r11
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    # Step 11: (0,4) -> r13, r9
    movq %r13, %rax
    cmpq %r9, %r13
    cmovg %r9, %r13
    cmovg %rax, %r9

    # Step 12: (3,7) -> r8, rbp
    movq %r8, %rax
    cmpq %rbp, %r8
    cmovg %rbp, %r8
    cmovg %rax, %rbp

    # Step 13: (1,5) -> r14, r10
    movq %r14, %rax
    cmpq %r10, %r14
    cmovg %r10, %r14
    cmovg %rax, %r10

    # Step 14: (2,6) -> r15, r11
    movq %r15, %rax
    cmpq %r11, %r15
    cmovg %r11, %r15
    cmovg %rax, %r11

    # Step 15: (1,4) -> r14, r9
    movq %r14, %rax
    cmpq %r9, %r14
    cmovg %r9, %r14
    cmovg %rax, %r9

    # Step 16: (3,6) -> r8, r11
    movq %r8, %rax
    cmpq %r11, %r8
    cmovg %r11, %r8
    cmovg %rax, %r11

    # Step 17: (2,4) -> r15, r9
    movq %r15, %rax
    cmpq %r9, %r15
    cmovg %r9, %r15
    cmovg %rax, %r9

    # Step 18: (3,5) -> r8, r10
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    # Step 19: (3,4) -> r8, r9
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    # Store 8 sorted elements back
    movq %r13, 0*8(%rsi)
    movq %r14, 1*8(%rsi)
    movq %r15, 2*8(%rsi)
    movq %r8,  3*8(%rsi)
    movq %r9,  4*8(%rsi)
    movq %r10, 5*8(%rsi)
    movq %r11, 6*8(%rsi)
    movq %rbp, 7*8(%rsi)

    # Advance to next group
    addq $64, %rsi
    decq %r12
    jmp .Lgroup_loop

.Lall_done:
    popq %rbp
    ret
