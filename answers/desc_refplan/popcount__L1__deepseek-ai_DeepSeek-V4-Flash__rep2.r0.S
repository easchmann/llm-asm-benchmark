    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    test %rdi, %rdi
    jz .Ldone

    movq (%rsi), %rax          # v = *a
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax            # v = v - ((v >> 1) & mask1)

    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax            # v = (v & m2) + ((v >> 2) & m2)

    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax            # v = (v + (v >> 4)) & m4

    imulq %r11, %rax           # v * 0x0101010101010101
    shrq $56, %rax             # total in top byte

    movq %rax, (%rdx)          # *counts = result

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
