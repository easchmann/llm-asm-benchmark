    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    xorl %eax, %eax            # clear high bits
    testq %rdi, %rdi
    jz .Ldone

    # Use sorter network with 19 compare-exchange operations
    # Load all 8 elements into registers
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Sorting network: Batcher odd-even mergesort for 8 elements
    # Network uses 19 comparators

    # Layer 1: compare-exchange (0,1), (2,3), (4,5), (6,7)
    cmpq %r9, %r8
    jle 1f
    xchgq %r9, %r8
1:
    cmpq %r11, %r10
    jle 1f
    xchgq %r11, %r10
1:
    cmpq %r13, %r12
    jle 1f
    xchgq %r13, %r12
1:
    cmpq %r15, %r14
    jle 1f
    xchgq %r15, %r14
1:

    # Layer 2: compare-exchange (0,2), (1,3), (4,6), (5,7)
    cmpq %r10, %r8
    jle 1f
    xchgq %r10, %r8
1:
    cmpq %r11, %r9
    jle 1f
    xchgq %r11, %r9
1:
    cmpq %r14, %r12
    jle 1f
    xchgq %r14, %r12
1:
    cmpq %r15, %r13
    jle 1f
    xchgq %r15, %r13
1:

    # Layer 3: compare-exchange (1,2), (5,6)
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:
    cmpq %r14, %r13
    jle 1f
    xchgq %r14, %r13
1:

    # Layer 4: compare-exchange (0,4), (1,5), (2,6), (3,7)
    cmpq %r12, %r8
    jle 1f
    xchgq %r12, %r8
1:
    cmpq %r13, %r9
    jle 1f
    xchgq %r13, %r9
1:
    cmpq %r14, %r10
    jle 1f
    xchgq %r14, %r10
1:
    cmpq %r15, %r11
    jle 1f
    xchgq %r15, %r11
1:

    # Layer 5: compare-exchange (2,4), (3,5)
    cmpq %r12, %r10
    jle 1f
    xchgq %r12, %r10
1:
    cmpq %r13, %r11
    jle 1f
    xchgq %r13, %r11
1:

    # Layer 6: compare-exchange (1,2), (3,4), (5,6)
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:
    cmpq %r12, %r11
    jle 1f
    xchgq %r12, %r11
1:
    cmpq %r14, %r13
    jle 1f
    xchgq %r14, %r13
1:

    # Layer 7: compare-exchange (2,3), (4,5)
    cmpq %r11, %r10
    jle 1f
    xchgq %r11, %r10
1:
    cmpq %r13, %r12
    jle 1f
    xchgq %r13, %r12
1:

    # Store sorted values back
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    # Advance to next group
    addq $64, %rsi
    subq $8, %rdi
    jnz .Lloop

.Lloop:
    # Load next group
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    # Apply same sorting network
    cmpq %r9, %r8
    jle 1f
    xchgq %r9, %r8
1:
    cmpq %r11, %r10
    jle 1f
    xchgq %r11, %r10
1:
    cmpq %r13, %r12
    jle 1f
    xchgq %r13, %r12
1:
    cmpq %r15, %r14
    jle 1f
    xchgq %r15, %r14
1:
    cmpq %r10, %r8
    jle 1f
    xchgq %r10, %r8
1:
    cmpq %r11, %r9
    jle 1f
    xchgq %r11, %r9
1:
    cmpq %r14, %r12
    jle 1f
    xchgq %r14, %r12
1:
    cmpq %r15, %r13
    jle 1f
    xchgq %r15, %r13
1:
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:
    cmpq %r14, %r13
    jle 1f
    xchgq %r14, %r13
1:
    cmpq %r12, %r8
    jle 1f
    xchgq %r12, %r8
1:
    cmpq %r13, %r9
    jle 1f
    xchgq %r13, %r9
1:
    cmpq %r14, %r10
    jle 1f
    xchgq %r14, %r10
1:
    cmpq %r15, %r11
    jle 1f
    xchgq %r15, %r11
1:
    cmpq %r12, %r10
    jle 1f
    xchgq %r12, %r10
1:
    cmpq %r13, %r11
    jle 1f
    xchgq %r13, %r11
1:
    cmpq %r10, %r9
    jle 1f
    xchgq %r10, %r9
1:
    cmpq %r12, %r11
    jle 1f
    xchgq %r12, %r11
1:
    cmpq %r14, %r13
    jle 1f
    xchgq %r14, %r13
1:
    cmpq %r11, %r10
    jle 1f
    xchgq %r11, %r10
1:
    cmpq %r13, %r12
    jle 1f
    xchgq %r13, %r12
1:

    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    addq $64, %rsi
    subq $8, %rdi
    jnz .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
