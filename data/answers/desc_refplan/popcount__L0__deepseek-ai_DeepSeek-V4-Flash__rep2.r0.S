    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Save constants in caller-saved registers
    movabs $0x5555555555555555, %r8   # 0101... for adjacent bits
    movabs $0x3333333333333333, %r9   # 0011... for 2-bit fields
    movabs $0x0F0F0F0F0F0F0F0F, %r10  # 00001111...
    movabs $0x0101010101010101, %r11  # multiplier for summing bytes

.Lloop:
    # while (n > 0)
    test %rdi, %rdi
    jz .Ldone

    # Load v = *a
    movq (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    # store result to *counts
    movq %rax, (%rdx)

    # advance pointers and decrement n
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
