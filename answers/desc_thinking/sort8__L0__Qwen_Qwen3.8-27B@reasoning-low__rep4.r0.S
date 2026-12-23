    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %rbx        # rbx = a (base pointer)
    movq %rdi, %rcx        # rcx = n
    shrq $3, %rcx          # rcx = n/8 (number of 8-element blocks)
    testq %rcx, %rcx
    je .Ldone

.Lloop:
    # Load 8 elements into registers
    movq  (%rbx), %r8      # v[0]
    movq  8(%rbx), %r9     # v[1]
    movq 16(%rbx), %r10    # v[2]
    movq 24(%rbx), %r11    # v[3]
    movq 32(%rbx), %r12    # v[4]
    movq 40(%rbx), %r13    # v[5]
    movq 48(%rbx), %r14    # v[6]
    movq 56(%rbx), %r15    # v[7]

    # Stage 1: compare-swap (0,1), (2,3), (4,5), (6,7)
    movq  %r8,  %rax
    cmpq  %r9,  %r8
    cmovgq %r9,  %r8
    cmovgq %rax, %r9
    movq  %r10, %rax
    cmpq  %r11, %r10
    cmovgq %r11, %r10
    cmovgq %rax, %r11
    movq  %r12, %rax
    cmpq  %r13, %r12
    cmovgq %r13, %r12
    cmovgq %rax, %r13
    movq  %r14, %rax
    cmpq  %r15, %r14
    cmovgq %r15, %r14
    cmovgq %rax, %r15

    # Stage 2: compare-swap (0,2), (1,3), (4,6), (5,7)
    movq  %r8,  %rax
    cmpq  %r10, %r8
    cmovgq %r10, %r8
    cmovgq %rax, %r10
    movq  %r9,  %rax
    cmpq  %r11, %r9
    cmovgq %r11, %r9
    cmovgq %rax, %r11
    movq  %r12, %rax
    cmpq  %r14, %r12
    cmovgq %r14, %r12
    cmovgq %rax, %r14
    movq  %r13, %rax
    cmpq  %r15, %r13
    cmovgq %r15, %r13
    cmovgq %rax, %r15

    # Stage 3: compare-swap (1,2), (5,6)
    movq  %r9,  %rax
    cmpq  %r10, %r9
    cmovgq %r10, %r9
    cmovgq %rax, %r10
    movq  %r13, %rax
    cmpq  %r14, %r13
    cmovgq %r14, %r13
    cmovgq %rax, %r14

    # Stage 4: compare-swap (0,4), (3,7), (1,5), (2,6)
    movq  %r8,  %rax
    cmpq  %r12, %r8
    cmovgq %r12, %r8
    cmovgq %rax, %r12
    movq  %r11, %rax
    cmpq  %r15, %r11
    cmovgq %r15, %r11
    cmovgq %rax, %r15
    movq  %r9,  %rax
    cmpq  %r13, %r9
    cmovgq %r13, %r9
    cmovgq %rax, %r13
    movq  %r10, %rax
    cmpq  %r14, %r10
    cmovgq %r14, %r10
    cmovgq %rax, %r14

    # Stage 5: compare-swap (1,4), (3,6)
    movq  %r9,  %rax
    cmpq  %r12, %r9
    cmovgq %r12, %r9
    cmovgq %rax, %r12
    movq  %r11, %rax
    cmpq  %r14, %r11
    cmovgq %r14, %r11
    cmovgq %rax, %r14

    # Stage 6: compare-swap (2,4), (3,5), (3,4)
    movq  %r10, %rax
    cmpq  %r12, %r10
    cmovgq %r12, %r10
    cmovgq %rax, %r12
    movq  %r11, %rax
    cmpq  %r13, %r11
    cmovgq %r13, %r11
    cmovgq %rax, %r13
    movq  %r11, %rax
    cmpq  %r12, %r11
    cmovgq %r12, %r11
    cmovgq %rax, %r12

    # Store 8 elements back
    movq %r8,  (%rbx)
    movq %r9,  8(%rbx)
    movq %r10, 16(%rbx)
    movq %r11, 24(%rbx)
    movq %r12, 32(%rbx)
    movq %r13, 40(%rbx)
    movq %r14, 48(%rbx)
    movq %r15, 56(%rbx)

    addq $64, %rbx
    decq %rcx
    jne  .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
