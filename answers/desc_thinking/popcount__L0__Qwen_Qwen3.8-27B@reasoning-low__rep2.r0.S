    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    testq %rdi, %rdi
    jle   .Ldone

    xorq  %rcx, %rcx
.Lloop:
    movq  (%rsi, %rcx, 8), %rax
    popcntq %rax, %rax
    movq  %rax, (%rdx, %rcx, 8)
    incq  %rcx
    cmpq  %rcx, %rdi
    jl    .Lloop
.Ldone:
    ret
