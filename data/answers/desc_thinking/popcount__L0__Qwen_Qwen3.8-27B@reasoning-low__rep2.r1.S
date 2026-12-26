    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    testq %rdi, %rdi
    jle   .Ldone

    movq  %rdx, %r9       # save counts pointer (rdx clobbered by mulq)
    xorq  %rcx, %rcx
.Lloop:
    movq  (%rsi, %rcx, 8), %rax

    # Software popcount (Hacker's Delight)
    movq  %rax, %r8
    shrq  $1, %r8
    andq  $0x5555555555555555, %r8
    subq  %r8, %rax

    movq  %rax, %r8
    shrq  $2, %r8
    andq  $0x3333333333333333, %r8
    addq  %r8, %rax

    movq  %rax, %r8
    shrq  $4, %r8
    addq  %r8, %rax
    andq  $0x0F0F0F0F0F0F0F0F, %rax

    movabsq $0x0101010101010101, %r8
    mulq   %r8
    shrq   $56, %rax

    movq  %rax, (%r9, %rcx, 8)
    incq  %rcx
    cmpq  %rcx, %rdi
    jl    .Lloop
.Ldone:
    ret
