# void popcount(long n, const unsigned long *a, long *counts)
#
# rdi = n, rsi = a, rdx = counts
# Uses popcnt instruction (SSE4.2 / part of common x86-64 extensions) scalar loop.
# This avoids calling any other function and uses only basic integer instructions.

    .text
    .globl popcount
    .type popcount, @function

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # index i = 0

.Lloop:
    movq    (%rsi, %rcx, 8), %rax   # load a[i]
    popcnt  %rax, %rax              # count bits
    movq    %rax, (%rdx, %rcx, 8)   # counts[i] = popcount
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
