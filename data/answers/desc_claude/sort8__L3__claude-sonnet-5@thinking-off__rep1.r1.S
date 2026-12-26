.globl sort8
.type sort8,@function

sort8:
    # rdi = n, rsi = a
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx        # rcx = group index * 8 (element offset)

.Lloop:
    movq    %rsi, %rax
    leaq    (%rax,%rcx,8), %rax   # rax = pointer to current group of 8

    movq    0(%rax), %r8
    movq    8(%rax), %r9
    movq    16(%rax), %r10
    movq    24(%rax), %r11
    movq    32(%rax), %r12
    movq    40(%rax), %r13
    movq    48(%rax), %r14
    movq    56(%rax), %r15

    # Batcher's odd-even merge sort network for 8 elements, 19 compare-exchanges
    # pairs (0-indexed): 
    # (0,1)(2,3)(4,5)(6,7)
    # (0,2)(1,3)(4,6)(5,7)
    # (1,2)(5,6)(0,4)(3,7)
    # (1,5)(2,6)
    # (1,4)(3,6)
    # (2,4)(3,5)
    # (3,4)

    # macro-like compare-swap using cmovg: if a>b swap
    # (0,1)
    movq    %r8, %rbx
    cmpq    %r9, %rbx
    cmovg   %r9, %r8
    cmovg   %rbx, %r9
    # (2,3)
    movq    %r10, %rbx
    cmpq    %r11, %rbx
    cmovg   %r11, %r10
    cmovg   %rbx, %r11
    # (4,5)
    movq    %r12, %rbx
    cmpq    %r13, %rbx
    cmovg   %r13, %r12
    cmovg   %rbx, %r13
    # (6,7)
    movq    %r14, %rbx
    cmpq    %r15, %rbx
    cmovg   %r15, %r14
    cmovg   %rbx, %r15

    # (0,2)
    movq    %r8, %rbx
    cmpq    %r10, %rbx
    cmovg   %r10, %r8
    cmovg   %rbx, %r10
    # (1,3)
    movq    %r9, %rbx
    cmpq    %r11, %rbx
    cmovg   %r11, %r9
    cmovg   %rbx, %r11
    # (4,6)
    movq    %r12, %rbx
    cmpq    %r14, %rbx
    cmovg   %r14, %r12
    cmovg   %rbx, %r14
    # (5,7)
    movq    %r13, %rbx
    cmpq    %r15, %rbx
    cmovg   %r15, %r13
    cmovg   %rbx, %r15

    # (1,2)
    movq    %r9, %rbx
    cmpq    %r10, %rbx
    cmovg   %r10, %r9
    cmovg   %rbx, %r10
    # (5,6)
    movq    %r13, %rbx
    cmpq    %r14, %rbx
    cmovg   %r14, %r13
    cmovg   %rbx, %r14
    # (0,4)
    movq    %r8, %rbx
    cmpq    %r12, %rbx
    cmovg   %r12, %r8
    cmovg   %rbx, %r12
    # (3,7)
    movq    %r11, %rbx
    cmpq    %r15, %rbx
    cmovg   %r15, %r11
    cmovg   %rbx, %r15

    # (1,5)
    movq    %r9, %rbx
    cmpq    %r13, %rbx
    cmovg   %r13, %r9
    cmovg   %rbx, %r13
    # (2,6)
    movq    %r10, %rbx
    cmpq    %r14, %rbx
    cmovg   %r14, %r10
    cmovg   %rbx, %r14

    # (1,4)
    movq    %r9, %rbx
    cmpq    %r12, %rbx
    cmovg   %r12, %r9
    cmovg   %rbx, %r12
    # (3,6)
    movq    %r11, %rbx
    cmpq    %r14, %rbx
    cmovg   %r14, %r11
    cmovg   %rbx, %r14

    # (2,4)
    movq    %r10, %rbx
    cmpq    %r12, %rbx
    cmovg   %r12, %r10
    cmovg   %rbx, %r12
    # (3,5)
    movq    %r11, %rbx
    cmpq    %r13, %rbx
    cmovg   %r13, %r11
    cmovg   %rbx, %r13

    # (3,4)
    movq    %r11, %rbx
    cmpq    %r12, %rbx
    cmovg   %r12, %r11
    cmovg   %rbx, %r12

    movq    %r8, 0(%rax)
    movq    %r9, 8(%rax)
    movq    %r10, 16(%rax)
    movq    %r11, 24(%rax)
    movq    %r12, 32(%rax)
    movq    %r13, 40(%rax)
    movq    %r14, 48(%rax)
    movq    %r15, 56(%rax)

    addq    $8, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
