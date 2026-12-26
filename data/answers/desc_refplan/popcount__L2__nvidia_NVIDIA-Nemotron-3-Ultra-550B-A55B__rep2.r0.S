.text
.globl popcount
.type popcount, @function
popcount:
    # Load constants into caller-saved registers
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    # Load 64-bit element from a
    movq (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555555555555555)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    # Store 64-bit popcount to counts
    movq %rax, (%rdx)

    # Advance pointers and loop
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

    ret
.size popcount, .-popcount
