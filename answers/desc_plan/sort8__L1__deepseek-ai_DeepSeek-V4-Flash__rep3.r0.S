.globl sort8
sort8:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rax
    shrq    $3, %rax          # rax = n/8 (group count)
    testq   %rax, %rax
    jz      .Ldone

    xorl    %ecx, %ecx        # group index
    xorl    %edx, %edx        # byte offset

.Lloop:
    leaq    (%rsi,%rdx), %r8  # pointer to group start

    movq    0(%r8), %r8
    movq    8(%r8), %r9
    movq    16(%r8), %r10
    movq    24(%r8), %r11
    movq    32(%r8), %r12
    movq    40(%r8), %r13
    movq    48(%r8), %r14
    movq    56(%r8), %r15

    # Sorting network for 8 elements, using rdi and rbx as temps
    # Step 1: (0,1), (2,3), (4,5), (6,7)
    movq    %r8, %rdi
    movq    %r9, %rbx
    cmpq    %r8, %r9
    cmovg   %rbx, %r8
    cmovg   %rdi, %r9

    movq    %r10, %rdi
    movq    %r11, %rbx
    cmpq    %r10, %r11
    cmovg   %rbx, %r10
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r13, %rbx
    cmpq    %r12, %r13
    cmovg   %rbx, %r12
    cmovg   %rdi, %r13

    movq    %r14, %rdi
    movq    %r15, %rbx
    cmpq    %r14, %r15
    cmovg   %rbx, %r14
    cmovg   %rdi, %r15

    # Step 2: (1,2), (3,4), (5,6)
    movq    %r9, %rdi
    movq    %r10, %rbx
    cmpq    %r9, %r10
    cmovg   %rbx, %r9
    cmovg   %rdi, %r10

    movq    %r11, %rdi
    movq    %r12, %rbx
    cmpq    %r11, %r12
    cmovg   %rbx, %r11
    cmovg   %rdi, %r12

    movq    %r13, %rdi
    movq    %r14, %rbx
    cmpq    %r13, %r14
    cmovg   %rbx, %r13
    cmovg   %rdi, %r14

    # Step 3: (0,3), (4,7)
    movq    %r8, %rdi
    movq    %r11, %rbx
    cmpq    %r8, %r11
    cmovg   %rbx, %r8
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r15, %rbx
    cmpq    %r12, %r15
    cmovg   %rbx, %r12
    cmovg   %rdi, %r15

    # Step 4: (1,4), (2,5), (3,6)
    movq    %r9, %rdi
    movq    %r12, %rbx
    cmpq    %r9, %r12
    cmovg   %rbx, %r9
    cmovg   %rdi, %r12

    movq    %r10, %rdi
    movq    %r13, %rbx
    cmpq    %r10, %r13
    cmovg   %rbx, %r10
    cmovg   %rdi, %r13

    movq    %r11, %rdi
    movq    %r14, %rbx
    cmpq    %r11, %r14
    cmovg   %rbx, %r11
    cmovg   %rdi, %r14

    # Step 5: (0,2), (1,3), (4,6), (5,7)
    movq    %r8, %rdi
    movq    %r10, %rbx
    cmpq    %r8, %r10
    cmovg   %rbx, %r8
    cmovg   %rdi, %r10

    movq    %r9, %rdi
    movq    %r11, %rbx
    cmpq    %r9, %r11
    cmovg   %rbx, %r9
    cmovg   %rdi, %r11

    movq    %r12, %rdi
    movq    %r14, %rbx
    cmpq    %r12, %r14
    cmovg   %rbx, %r12
    cmovg   %rdi, %r14

    movq    %r13, %rdi
    movq    %r15, %rbx
    cmpq    %r13, %r15
    cmovg   %rbx, %r13
    cmovg   %rdi, %r15

    # Step 6: (1,2), (3,4), (5,6)
    movq    %r9, %rdi
    movq    %r10, %rbx
    cmpq    %r9, %r10
    cmovg   %rbx, %r9
    cmovg   %rdi, %r10

    movq    %r11, %rdi
    movq    %r12, %rbx
    cmpq    %r11, %r12
    cmovg   %rbx, %r11
    cmovg   %rdi, %r12

    movq    %r13, %rdi
    movq    %r14, %rbx
    cmpq    %r13, %r14
    cmovg   %rbx, %r13
    cmovg   %rdi, %r14

    # Store sorted values back
    movq    %r8, 0(%rsi,%rdx)
    movq    %r9, 8(%rsi,%rdx)
    movq    %r10, 16(%rsi,%rdx)
    movq    %r11, 24(%rsi,%rdx)
    movq    %r12, 32(%rsi,%rdx)
    movq    %r13, 40(%rsi,%rdx)
    movq    %r14, 48(%rsi,%rdx)
    movq    %r15, 56(%rsi,%rdx)

    addq    $64, %rdx
    incq    %rcx
    cmpq    %rax, %rcx
    jb      .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
