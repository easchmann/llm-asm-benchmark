    .text
    .globl sort8
    .type sort8, @function

# void sort8(long n, long *a)
# n is positive multiple of 8, a points to array of n longs
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r13
    shrq    $3, %r13               # number of groups = n/8
    testq   %r13, %r13
    jz      .Ldone

    movq    %rsi, %r12             # current group pointer
    xorl    %ebx, %ebx

.Lloop:
    # Load 8 longs into r8, r9, r10, r11, r14, r15, rax, rcx
    movq    (%r12), %r8
    movq    8(%r12), %r9
    movq    16(%r12), %r10
    movq    24(%r12), %r11
    movq    32(%r12), %r14
    movq    40(%r12), %r15
    movq    48(%r12), %rax
    movq    56(%r12), %rcx

    # Sorting network for 8 elements (ascending), using branch-free compare-exchange
    # Bitonic sort network: 19 stages (27 compare-exchanges)

    # Stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdx
    cmovg   %r8, %r9
    cmovg   %rdx, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdx
    cmovg   %r10, %r11
    cmovg   %rdx, %r10

    cmpq    %r15, %r14
    cmovg   %r15, %rdx
    cmovg   %r14, %r15
    cmovg   %rdx, %r14

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdx
    cmovg   %rax, %rcx
    cmovg   %rdx, %rax

    # Stage: (0,2), (1,3), (4,6), (5,7)
    cmpq    %r10, %r8
    cmovg   %r10, %rdx
    cmovg   %r8, %r10
    cmovg   %rdx, %r8

    cmpq    %r11, %r9
    cmovg   %r11, %rdx
    cmovg   %r9, %r11
    cmovg   %rdx, %r9

    cmpq    %rax, %r14
    cmovg   %rax, %rdx
    cmovg   %r14, %rax
    cmovg   %rdx, %r14

    cmpq    %rcx, %r15
    cmovg   %rcx, %rdx
    cmovg   %r15, %rcx
    cmovg   %rdx, %r15

    # Stage: (1,2), (5,6)
    cmpq    %r10, %r9
    cmovg   %r10, %rdx
    cmovg   %r9, %r10
    cmovg   %rdx, %r9

    cmpq    %rax, %r15
    cmovg   %rax, %rdx
    cmovg   %r15, %rax
    cmovg   %rdx, %r15

    # Stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdx
    cmovg   %r8, %r9
    cmovg   %rdx, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdx
    cmovg   %r10, %r11
    cmovg   %rdx, %r10

    cmpq    %r15, %r14
    cmovg   %r15, %rdx
    cmovg   %r14, %r15
    cmovg   %rdx, %r14

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdx
    cmovg   %rax, %rcx
    cmovg   %rdx, %rax

    # Stage: (0,4), (1,5), (2,6), (3,7)
    cmpq    %r14, %r8
    cmovg   %r14, %rdx
    cmovg   %r8, %r14
    cmovg   %rdx, %r8

    cmpq    %r15, %r9
    cmovg   %r15, %rdx
    cmovg   %r9, %r15
    cmovg   %rdx, %r9

    cmpq    %rax, %r10
    cmovg   %rax, %rdx
    cmovg   %r10, %rax
    cmovg   %rdx, %r10

    cmpq    %rcx, %r11
    cmovg   %rcx, %rdx
    cmovg   %r11, %rcx
    cmovg   %rdx, %r11

    # Stage: (1,2), (3,4), (5,6)
    cmpq    %r10, %r9
    cmovg   %r10, %rdx
    cmovg   %r9, %r10
    cmovg   %rdx, %r9

    cmpq    %r14, %r11
    cmovg   %r14, %rdx
    cmovg   %r11, %r14
    cmovg   %rdx, %r11

    cmpq    %rax, %r15
    cmovg   %rax, %rdx
    cmovg   %r15, %rax
    cmovg   %rdx, %r15

    # Stage: (2,3), (4,5)
    cmpq    %r11, %r10
    cmovg   %r11, %rdx
    cmovg   %r10, %r11
    cmovg   %rdx, %r10

    cmpq    %r15, %r14
    cmovg   %r15, %rdx
    cmovg   %r14, %r15
    cmovg   %rdx, %r14

    # Final clean-up stage: (0,1), (2,3), (4,5), (6,7)
    cmpq    %r9, %r8
    cmovg   %r9, %rdx
    cmovg   %r8, %r9
    cmovg   %rdx, %r8

    cmpq    %r11, %r10
    cmovg   %r11, %rdx
    cmovg   %r10, %r11
    cmovg   %rdx, %r10

    cmpq    %r15, %r14
    cmovg   %r15, %rdx
    cmovg   %r14, %r15
    cmovg   %rdx, %r14

    cmpq    %rcx, %rax
    cmovg   %rcx, %rdx
    cmovg   %rax, %rcx
    cmovg   %rdx, %rax

    # Store back sorted values
    movq    %r8, (%r12)
    movq    %r9, 8(%r12)
    movq    %r10, 16(%r12)
    movq    %r11, 24(%r12)
    movq    %r14, 32(%r12)
    movq    %r15, 40(%r12)
    movq    %rax, 48(%r12)
    movq    %rcx, 56(%r12)

    addq    $64, %r12
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lloop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size sort8, .-sort8
