.file "popcount.S"
.text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    xorl %eax, %eax
.Lloop:
    movq (%rsi,%rax,8), %rcx
    # count bits in %rcx using SWAR
    movq %rcx, %r8
    shrq $1, %r8
    movabsq $0x5555555555555555, %r9
    andq %r9, %r8
    subq %r8, %rcx

    movq %rcx, %r8
    movabsq $0x3333333333333333, %r9
    andq %r9, %r8
    shrq $2, %rcx
    andq %r9, %rcx
    addq %r8, %rcx

    movq %rcx, %r8
    movabsq $0x0F0F0F0F0F0F0F0F, %r9
    andq %r9, %r8
    shrq $4, %rcx
    andq %r9, %rcx
    addq %r8, %rcx

    movabsq $0x0101010101010101, %r9
    imulq %r9, %rcx
    shrq $56, %rcx

    movq %rcx, (%rdx,%rax,8)
    incq %rax
    cmpq %rdi, %rax
    jl .Lloop
    ret
.size popcount, .-popcount
.section .note.GNU-stack, "", @progbits
