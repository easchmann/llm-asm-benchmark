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

    vmovq   (%rsi,%rcx,8), %xmm0    # load a[i]
    vpopcntq %xmm0, %xmm0           # popcount (AVX2)
    vmovq   %xmm0, (%rdx,%rcx,8)    # store to counts[i]

    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
