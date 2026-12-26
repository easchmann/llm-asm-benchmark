    .text
    .globl sort8
sort8:
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %rbx       # rbx = n
    shrq $3, %rbx         # rbx = n/8  (number of blocks)
    movq %rsi, %r12       # r12 = a (base pointer)
    movq %r12, %r13       # r13 = current block pointer

.Louter:
    testq %rbx, %rbx
    jz .Ldone

    # Step  0: (0,1)
    movq 0(%r13), %rax
    movq 8(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 0(%r13)
    movq %rdx, 8(%r13)

    # Step  1: (2,3)
    movq 16(%r13), %rax
    movq 24(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 16(%r13)
    movq %rdx, 24(%r13)

    # Step  2: (4,5)
    movq 32(%r13), %rax
    movq 40(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 32(%r13)
    movq %rdx, 40(%r13)

    # Step  3: (6,7)
    movq 48(%r13), %rax
    movq 56(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 48(%r13)
    movq %rdx, 56(%r13)

    # Step  4: (0,2)
    movq 0(%r13), %rax
    movq 16(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 0(%r13)
    movq %rdx, 16(%r13)

    # Step  5: (1,3)
    movq 8(%r13), %rax
    movq 24(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 8(%r13)
    movq %rdx, 24(%r13)

    # Step  6: (4,6)
    movq 32(%r13), %rax
    movq 48(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 32(%r13)
    movq %rdx, 48(%r13)

    # Step  7: (5,7)
    movq 40(%r13), %rax
    movq 56(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 40(%r13)
    movq %rdx, 56(%r13)

    # Step  8: (1,2)
    movq 8(%r13), %rax
    movq 16(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 8(%r13)
    movq %rdx, 16(%r13)

    # Step  9: (5,6)
    movq 40(%r13), %rax
    movq 48(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 40(%r13)
    movq %rdx, 48(%r13)

    # Step 10: (0,4)
    movq 0(%r13), %rax
    movq 32(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 0(%r13)
    movq %rdx, 32(%r13)

    # Step 11: (3,7)
    movq 24(%r13), %rax
    movq 56(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 24(%r13)
    movq %rdx, 56(%r13)

    # Step 12: (1,5)
    movq 8(%r13), %rax
    movq 40(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 8(%r13)
    movq %rdx, 40(%r13)

    # Step 13: (2,6)
    movq 16(%r13), %rax
    movq 48(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 16(%r13)
    movq %rdx, 48(%r13)

    # Step 14: (1,4)
    movq 8(%r13), %rax
    movq 32(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 8(%r13)
    movq %rdx, 32(%r13)

    # Step 15: (3,6)
    movq 24(%r13), %rax
    movq 48(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 24(%r13)
    movq %rdx, 48(%r13)

    # Step 16: (2,4)
    movq 16(%r13), %rax
    movq 32(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 16(%r13)
    movq %rdx, 32(%r13)

    # Step 17: (3,5)
    movq 24(%r13), %rax
    movq 40(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 24(%r13)
    movq %rdx, 40(%r13)

    # Step 18: (3,4)
    movq 24(%r13), %rax
    movq 32(%r13), %rdx
    movq %rax, %r8
    cmpq %rdx, %rax
    cmovgq %rdx, %r8
    cmovgq %rax, %rdx
    movq %r8, 24(%r13)
    movq %rdx, 32(%r13)

    addq $64, %r13
    decq %rbx
    jmp .Louter

.Ldone:
    popq %r13
    popq %r12
    popq %rbx
    ret
