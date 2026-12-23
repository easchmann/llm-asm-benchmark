    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    testq %rdi, %rdi
    jle   .Ldone

    movq  %rdx, %r9       # save counts pointer
    xorq  %rcx, %rcx

    # Load 64-bit constants into registers (can't use as andq immediates)
    movabsq $0x5555555555555555, %r11
    movabsq $0x3333333333333333, %r10
    movabsq $0x0F0F0F0F0F0F0F0F, %r8

.Lloop:
    movq  (%rsi, %rcx, 8), %rax

    # Software popcount (Hacker's Delight)
    movq  %rax, %rdx
    shrq  $1, %rdx
    andq  %r11, %rdx
    subq  %rdx, %rax

    movq  %rax, %rdx
    shrq  $2, %rdx
    andq  %r10, %rdx
    addq  %rdx, %rax

    movq  %rax, %rdx
    shrq  $4, %rdx
    addq  %rdx, %rax
    andq  %r8, %rax

    movabsq $0x0101010101010101, %rdx
    mulq   %rdx
    shrq   $56, %rax

    movq  %rax, (%r9, %rcx, 8)
    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Lloop
.Ldone:
    ret
