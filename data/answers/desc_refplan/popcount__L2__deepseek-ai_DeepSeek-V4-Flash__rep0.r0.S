.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    # r8  = 0x5555555555555555
    # r9  = 0x3333333333333333
    # r10 = 0x0F0F0F0F0F0F0F0F
    # r11 = 0x0101010101010101

    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    test %rdi, %rdi
    jz   .Ldone

    movq (%rsi), %rax          # v = *a
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax            # v = v - ((v >> 1) & 0x555...)

    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax            # v = (v & 0x333...) + ((v >> 2) & 0x333...)

    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax            # v = (v + (v >> 4)) & 0x0F0F...

    imulq %r11, %rax           # v *= 0x0101...
    shrq $56, %rax             # result = v >> 56

    movq %rax, (%rdx)          # *counts = result

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp  .Lloop

.Ldone:
    ret
