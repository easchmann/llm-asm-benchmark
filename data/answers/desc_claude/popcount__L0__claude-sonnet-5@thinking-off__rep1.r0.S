# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts

    .globl popcount
    .type popcount,@function

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # index i = 0

.Lloop:
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
