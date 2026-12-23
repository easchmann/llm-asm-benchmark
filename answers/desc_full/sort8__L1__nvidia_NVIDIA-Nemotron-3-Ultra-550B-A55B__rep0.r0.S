.section .text
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers we will use (r12-r15)
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = a
    movq %rdi, %rcx       # rcx = n
    shrq $3, %rcx         # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    # Load 8 elements from (%rsi) into r8-r15
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sorting network for 8 elements (Batcher's odd-even merge)
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq %r9, %r8
    movq %r8, %rax
    cmovg %r9, %r8
    cmovg %rax, %r9

    cmpq %r11, %r10
    movq %r10, %rax
    cmovg %r11, %r10
    cmovg %rax, %r11

    cmpq %r13, %r12
    movq %r12, %rax
    cmovg %r13, %r12
    cmovg %rax, %r13

    cmpq %r15, %r14
    movq %r14, %rax
    cmovg %r15, %r14
    cmovg %rax, %r15

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq %r10, %r8
    movq %r8, %rax
    cmovg %r10, %r8
    cmovg %rax, %r10

    cmpq %r11, %r9
    movq %r9, %rax
    cmovg %r11, %r9
    cmovg %rax, %r11

    cmpq %r14, %r12
    movq %r12, %rax
    cmovg %r14, %r12
    cmovg %rax, %r14

    cmpq %r15, %r13
    movq %r13, %rax
    cmovg %r15, %r13
    cmovg %rax, %r15

    # Stage 3: (1,2), (5,6)
    cmpq %r10, %r9
    movq %r9, %rax
    cmovg %r10, %r9
    cmovg %rax, %r10

    cmpq %r14, %r13
    movq %r13, %rax
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    cmpq %r12, %r8
    movq %r8, %rax
    cmovg %r12, %r8
    cmovg %rax, %r12

    cmpq %r13, %r9
    movq %r9, %rax
    cmovg %r13, %r9
    cmovg %rax, %r13

    cmpq %r14, %r10
    movq %r10, %rax
    cmovg %r14, %r10
    cmovg %rax, %r14

    cmpq %r15, %r11
    movq %r11, %rax
    cmovg %r15, %r11
    cmovg %rax, %r15

    # Stage 5: (2,4), (3,5)
    cmpq %r12, %r10
    movq %r10, %rax
    cmovg %r12, %r10
    cmovg %rax, %r12

    cmpq %r13, %r11
    movq %r11, %rax
    cmovg %r13, %r11
    cmovg %rax, %r13

    # Stage 6: (1,2), (3,4), (5,6)
    cmpq %r10, %r9
    movq %r9, %rax
    cmovg %r10, %r9
    cmovg %rax, %r10

    cmpq %r12, %r11
    movq %r11, %rax
    cmovg %r12, %r11
    cmovg %rax, %r12

    cmpq %r14, %r13
    movq %r13, %rax
    cmovg %r14, %r13
    cmovg %rax, %r14

    # Stage 7: (2,3), (4,5)
    cmpq %r11, %r10
    movq %r10, %rax
    cmovg %r11, %r10
    cmovg %rax, %r11

    cmpq %r13, %r12
    movq %r12, %rax
    cmovg %r13, %r12
    cmovg %rax, %r13

    # Stage 8: (3,4)
    cmpq %r12, %r11
    movq %r11, %rax
    cmovg %r12, %r11
    cmovg %rax, %r12

    # Store sorted elements back
    movq %r8, (%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    # Next group
    addq $64, %rsi
    decq %rcx
    jnz .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    retq
.size sort8, .-sort8
