    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Function signature:
    #   void popcount(long n, const unsigned long *a, long *counts)
    #   rdi = n, rsi = a, rdx = counts

    xorl    %ecx, %ecx              # i = 0

.Lloop:
    cmpq    %rcx, %rdi
    jle     .Ldone                  # if i >= n, exit

    movq    (%rsi,%rcx,8), %rax     # load a[i]
    popcntq %rax, %rax              # count bits
    movq    %rax, (%rdx,%rcx,8)     # store to counts[i]

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
