    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Keep n in rcx for the loop
    movq    %rdi, %rcx
    xorl    %eax, %eax                # i = 0

.Lloop:
    # if i >= n, end
    cmpq    %rcx, %rax
    jge     .Lend

    # v = a[i]
    movq    (%rsi, %rax, 8), %r8
    xorl    %r9d, %r9d                # c = 0

.Lcount:
    testq   %r8, %r8
    jz      .Lstore
    # v &= v - 1
    leaq    -1(%r8), %r10
    andq    %r10, %r8
    incl    %r9d
    jmp     .Lcount

.Lstore:
    movq    %r9, (%rdx, %rax, 8)
    incq    %rax
    jmp     .Lloop

.Lend:
    ret
    .size popcount, .-popcount
