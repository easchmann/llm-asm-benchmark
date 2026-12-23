    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    testq %rdi, %rdi
    jle   .Ldone

    movq  %rdx, %r9       # save counts pointer
    xorq  %rcx, %rcx

    # Load 64-bit constants into registers
    movabsq $0x5555555555555555, %r11
    movabsq $0x3333333333333333, %r10
    movabsq $0x0F0F0F0F0F0F0F0F, %r8

.Lloop:
    movq  (%rsi, %rcx, 8), %rax

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq  %rax, %rdx
    shrq  $1, %rdx
    andq  %r11, %rdx
    subq  %rdx, %rax

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq  %rax, %rdx
    shrq  $2, %rdx
    andq  %r10, %rdx
    andq  %r10, %rax
    addq  %rdx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq  %rax, %rdx
    shrq  $4, %rdx
    addq  %rdx, %rax
    andq  %r8, %rax

    # Step 4: x = (x * 0x0101010101010101) >> 56
    movabsq $0x0101010101010101, %rdx
    mulq   %rdx
    shrq   $56, %rax

    movq  %rax, (%r9, %rcx, 8)
    incq  %rcx
    cmpq  %rdi, %rcx
    jl    .Lloop
.Ldone:
    ret
