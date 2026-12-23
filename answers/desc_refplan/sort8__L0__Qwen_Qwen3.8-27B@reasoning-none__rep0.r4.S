    .text
    .globl sort8

sort8:
    # System V: rdi = n, rsi = a
    # n is a positive multiple of 8

    # Save callee-saved registers we'll use: rbx, rbp, r12
    pushq %rbp
    pushq %rbx
    pushq %r12

    # Set up: rsi = pointer to current group, r12 = number of groups remaining
    movq %rdi, %r12
    shrq $3, %r12            # number of 8-element groups

.Lgroup_loop:
    testq %r12, %r12
    je .Lall_done

    # Load 8 elements from current group (pointed to by rsi)
    # Element 0 -> rax, Element 1 -> rcx, Element 2 -> rdx
    # Element 3 -> r8,  Element 4 -> r9,  Element 5 -> r10
    # Element 6 -> r11, Element 7 -> rbx
    movq 0*8(%rsi), %rax
    movq 1*8(%rsi), %rcx
    movq 2*8(%rsi), %rdx
    movq 3*8(%rsi), %r8
    movq 4*8(%rsi), %r9
    movq 5*8(%rsi), %r10
    movq 6*8(%rsi), %r11
    movq 7*8(%rsi), %rbx

    # Compare-exchange network, 19 steps
    # Pattern for (i, j) where reg_i and reg_j hold values:
    #   movq reg_i, %rbp
    #   cmpq reg_j, reg_i
    #   cmovg reg_j, reg_i
    #   cmovg %rbp, reg_j

    # Step 1: (0,1) -> rax, rcx
    movq %rax, %rbp
    cmpq %rcx, %rax
    cmovg %rcx, %rax
    cmovg %rbp, %rcx

    # Step 2: (2,3) -> rdx, r8
    movq %rdx, %rbp
    cmpq %r8, %rdx
    cmovg %r8, %rdx
    cmovg %rbp, %r8

    # Step 3: (4,5) -> r9, r10
    movq %r9, %rbp
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rbp, %r10

    # Step 4: (6,7) -> r11, rbx
    movq %r11, %rbp
    cmpq %rbx, %r11
    cmovg %rbx, %r11
    cmovg %rbp, %rbx

    # Step 5: (0,2) -> rax, rdx
    movq %rax, %rbp
    cmpq %rdx, %rax
    cmovg %rdx, %rax
    cmovg %rbp, %rdx

    # Step 6: (1,3) -> rcx, r8
    movq %rcx, %rbp
    cmpq %r8, %rcx
    cmovg %r8, %rcx
    cmovg %rbp, %r8

    # Step 7: (4,6) -> r9, r11
    movq %r9, %rbp
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rbp, %r11

    # Step 8: (5,7) -> r10, rbx
    movq %r10, %rbp
    cmpq %rbx, %r10
    cmovg %rbx, %r10
    cmovg %rbp, %rbx

    # Step 9: (1,2) -> rcx, rdx
    movq %rcx, %rbp
    cmpq %rdx, %rcx
    cmovg %rdx, %rcx
    cmovg %rbp, %rdx

    # Step 10: (5,6) -> r10, r11
    movq %r10, %rbp
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rbp, %r11

    # Step 11: (0,4) -> rax, r9
    movq %rax, %rbp
    cmpq %r9, %rax
    cmovg %r9, %rax
    cmovg %rbp, %r9

    # Step 12: (3,7) -> r8, rbx
    movq %r8, %rbp
    cmpq %rbx, %r8
    cmovg %rbx, %r8
    cmovg %rbp, %rbx

    # Step 13: (1,5) -> rcx, r10
    movq %rcx, %rbp
    cmpq %r10, %rcx
    cmovg %r10, %rcx
    cmovg %rbp, %r10

    # Step 14: (2,6) -> rdx, r11
    movq %rdx, %rbp
    cmpq %r11, %rdx
    cmovg %r11, %rdx
    cmovg %rbp, %r11

    # Step 15: (1,4) -> rcx, r9
    movq %rcx, %rbp
    cmpq %r9, %rcx
    cmovg %r9, %rcx
    cmovg %rbp, %r9

    # Step 16: (3,6) -> r8, r11
    movq %r8, %rbp
    cmpq %r11, %r8
    cmovg %r11, %r8
    cmovg %rbp, %r11

    # Step 17: (2,4) -> rdx, r9
    movq %rdx, %rbp
    cmpq %r9, %rdx
    cmovg %r9, %rdx
    cmovg %rbp, %r9

    # Step 18: (3,5) -> r8, r10
    movq %r8, %rbp
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rbp, %r10

    # Step 19: (3,4) -> r8, r9
    movq %r8, %rbp
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rbp, %r9

    # Store 8 sorted elements back
    movq %rax, 0*8(%rsi)
    movq %rcx, 1*8(%rsi)
    movq %rdx, 2*8(%rsi)
    movq %r8,  3*8(%rsi)
    movq %r9,  4*8(%rsi)
    movq %r10, 5*8(%rsi)
    movq %r11, 6*8(%rsi)
    movq %rbx, 7*8(%rsi)

    # Advance to next group
    addq $64, %rsi
    decq %r12
    jmp .Lgroup_loop

.Lall_done:
    popq %r12
    popq %rbx
    popq %rbp
    ret
