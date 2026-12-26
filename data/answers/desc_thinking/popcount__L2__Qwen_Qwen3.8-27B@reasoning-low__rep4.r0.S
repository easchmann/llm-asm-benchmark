.globl popcount
.type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    je      .Ldone

    # Compute tail = n & 3, main = n - tail
    movq    %rdi, %rax
    andq    $3, %rax            # rax = n & 3
    movq    %rax, %r9           # r9 = tail count
    subq    %rax, %rdi          # rdi = n - tail (multiple of 4)
    shrq    $2, %rdi            # rdi = number of groups of 4

    xorl    %r8d, %r8d          # r8 = 0 (element index)

.Lmain:
    testq   %rdi, %rdi
    je      .Ltail
    # Process 4 elements at r8
    movq    (%rsi, %r8, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %r8, 8)

    movq    8(%rsi, %r8, 8), %rax
    popcntq %rax, %rax
    movq    %rax, 8(%rdx, %r8, 8)

    movq    16(%rsi, %r8, 8), %rax
    popcntq %rax, %rax
    movq    %rax, 16(%rdx, %r8, 8)

    movq    24(%rsi, %r8, 8), %rax
    popcntq %rax, %rax
    movq    %rax, 24(%rdx, %r8, 8)

    addq    $4, %r8
    decq    %rdi
    jmp     .Lmain

.Ltail:
    testq   %r9, %r9
    je      .Ldone
.Ltail_loop:
    movq    (%rsi, %r8, 8), %rax
    popcntq %rax, %rax
    movq    %rax, (%rdx, %r8, 8)
    incq    %r8
    decq    %r9
    jne     .Ltail_loop

.Ldone:
    ret

.size popcount, .-popcount
