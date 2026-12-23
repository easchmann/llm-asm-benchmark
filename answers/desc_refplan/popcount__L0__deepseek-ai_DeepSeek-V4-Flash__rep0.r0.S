.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Use caller-saved registers only.
    # Load the constants we need.
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    # if rdi == 0, finish
    testq %rdi, %rdi
    jz .Ldone

    # Load current value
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

    # v = (v * 0x0101...) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    # store result to counts
    movq %rax, (%rdx)

    # advance pointers and decrement counter
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
