    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # %rdi = n, %rsi = a
    # Number of groups = n / 8
    movq %rdi, %rcx
    sarq $3, %rcx          # rcx = number of groups
    movq %rsi, %r8         # r8 = base pointer to array

    .Louter:
    testq %rcx, %rcx
    je .Lend_outer

    decq %rcx

    # Process one group of 8 elements starting at r8
    # Load 8 elements
    movq 0(%r8), %rax      # e0
    movq 8(%r8), %rbx      # e1
    movq 16(%r8), %r12     # e2
    movq 24(%r8), %r13     # e3
    movq 32(%r8), %r14     # e4
    movq 40(%r8), %r15     # e5
    movq 48(%r8), %rcx     # e6
    movq 56(%r8), %rdx     # e7

    # Sort these 8 values using comparison-exchange network

    # Round 1: compare (e0,e1), (e2,e3), (e4,e5), (e6,e7)
    cmpq %rbx, %rax
    jbe .L1a_done1
    xchgq %rax, %rbx
.L1a_done1:

    cmpq %r13, %r12
    jbe .L1b_done2
    xchgq %r12, %r13
.L1b_done2:

    cmpq %r15, %r14
    jbe .L1c_done3
    xchgq %r14, %r15
.L1c_done3:

    cmpq %rdx, %rcx
    jbe .L1d_done4
    xchgq %rcx, %rdx
.L1d_done4:

    # Round 2: compare (e0,e2), (e1,e3), (e4,e6), (e5,e7)
    cmpq %r12, %rax
    jbe .L2a_done1
    xchgq %rax, %r12
.L2a_done1:

    cmpq %r13, %rbx
    jbe .L2b_done2
    xchgq %rbx, %r13
.L2b_done2:

    cmpq %rcx, %r14
    jbe .L2c_done3
    xchgq %r14, %rcx
.L2c_done3:

    cmpq %rdx, %r15
    jbe .L2d_done4
    xchgq %r15, %rdx
.L2d_done4:

    # Round 3: compare (e0,e4), (e1,e5), (e2,e6), (e3,e7)
    cmpq %r14, %rax
    jbe .L3a_done1
    xchgq %rax, %r14
.L3a_done1:

    cmpq %r15, %rbx
    jbe .L3b_done2
    xchgq %rbx, %r15
.L3b_done2:

    cmpq %rcx, %r12
    jbe .L3c_done3
    xchgq %r12, %rcx
.L3c_done3:

    cmpq %rdx, %r13
    jbe .L3d_done4
    xchgq %r13, %rdx
.L3d_done4:

    # Round 4: compare (e1,e4), (e2,e5)
    cmpq %r14, %rbx
    jbe .L4a_done1
    xchgq %rbx, %r14
.L4a_done1:

    cmpq %r15, %r12
    jbe .L4b_done2
    xchgq %r12, %r15
.L4b_done2:

    # Round 5: compare (e2,e4)
    cmpq %r14, %r12
    jbe .L5a_done1
    xchgq %r12, %r14
.L5a_done1:

    # Store back
    movq %rax, 0(%r8)
    movq %rbx, 8(%r8)
    movq %r12, 16(%r8)
    movq %r13, 24(%r8)
    movq %r14, 32(%r8)
    movq %r15, 40(%r8)
    movq %rcx, 48(%r8)
    movq %rdx, 56(%r8)

    addq $64, %r8          # advance to next group
    jmp .Louter

.Lend_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size sort8, .-sort8
