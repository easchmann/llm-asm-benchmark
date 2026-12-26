# void popcount(long n, const unsigned long *a, long *counts)
#
# rdi = n
# rsi = a
# rdx = counts
#
# For each element, compute popcount of the 64-bit value using
# the POPCNT instruction and store the result (zero/sign-extended
# to 64 bits) into counts[i].

    .text
    .globl popcount
    .type popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # rcx = index i

.Lloop:
    movq    (%rsi, %rcx, 8), %rax   # load a[i]
    popcnt  %rax, %rax              # popcount into rax
    movq    %rax, (%rdx, %rcx, 8)   # store counts[i]

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size popcount, .-popcount
