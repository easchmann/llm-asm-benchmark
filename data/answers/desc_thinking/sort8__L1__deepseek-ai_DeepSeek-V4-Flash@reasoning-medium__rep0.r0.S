.text
.globl sort8
sort8:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rcx          # rcx = n
    shrq $3, %rcx            # rcx = n/8  (number of groups)
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    # Load 8 elements from a into r8-r15
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sorting network for 8 elements (19 comparators)
    # Step 1: (0,1), (2,3), (4,5), (6,7)
    movq %r8, %rax
    cmpq %r9, %r8
    cmovg %r9, %r8
    cmovg %rax, %r9

    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    movq %r12, %rax
    cmpq %r13, %r12
    cmovg %r13, %r12
    cmovg %rax, %r13

    movq %r14, %rax
    cmpq %r15, %r14
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    movq %r8, %rax
    cmpq %r10, %r8
    cmovg %r10, %r8
    cmovg %rax, %r10

    movq %r9, %rax
    cmpq %r11, %r9
    cmovg %r11, %r9
    cmovg %rax, %r11

    movq %r12, %rax
    cmpq %r14, %r12
    cmovg %r14, %r12
    cmovg %rax, %r14

    movq %r13, %rax
    cmpq %r15, %r13
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Step 3: (1,2), (5,6)
    movq %r9, %rax
    cmpq %r10, %r9
    cmovg %r10, %r9
    cmovg %rax, %r10

    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    movq %r8, %rax
    cmpq %r12, %r8
    cmovg %r12, %r8
    cmovg %rax, %r12

    movq %r9, %rax
    cmpq %r13, %r9
    cmovg %r13, %r9
    cmovg %rax, %r13

    movq %r10, %rax
    cmpq %r14, %r10
    cmovg %r14, %r10
    cmovg %rax, %r14

    movq %r11, %rax
    cmpq %r15, %r11
    cmovg %r15, %r11
    cmovg %rax, %r15

    # Step 5: (2,4), (3,5)
    movq %r10, %rax
    cmpq %r12, %r10
    cmovg %r12, %r10
    cmovg %rax, %r12

    movq %r11, %rax
    cmpq %r13, %r11
    cmovg %r13, %r11
    cmovg %rax, %r13

    # Step 6: (1,4), (3,6)
    movq %r9, %rax
    cmpq %r12, %r9
    cmovg %r12, %r9
    cmovg %rax, %r12

    movq %r11, %rax
    cmpq %r14, %r11
    cmovg %r14, %r11
    cmovg %rax, %r14

    # Step 7: (2,3), (5,6)
    movq %r10, %rax
    cmpq %r11, %r10
    cmovg %r11, %r10
    cmovg %rax, %r11

    movq %r13, %rax
    cmpq %r14, %r13
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Store sorted elements back to the group
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi           # advance to next group
    decq %rcx
    jnz .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
