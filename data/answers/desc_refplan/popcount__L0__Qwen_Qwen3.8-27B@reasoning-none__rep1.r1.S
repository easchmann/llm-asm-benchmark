    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    # Load masks
    mov $0x5555555555555555, %r8   # mask for 2-bit groups
    mov $0x3333333333333333, %r9   # mask for 4-bit groups
    mov $0x0f0f0f0f0f0f0f0f, %r10  # mask for 8-bit groups
    mov $0x0101010101010101, %r11  # multiplier

.Lloop:
    mov (%rsi), %rax              # load unsigned long v (sign doesn't matter for the bit ops)

    # v = v - ((v >> 1) & mask1)  -- count bits in pairs
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # v = (v & mask2) + ((v >> 2) & mask2)
    mov %rax, %rcx
    and %r9, %rax
    shr $2, %rcx
    and %r9, %rcx
    add %rcx, %rax

    # v = (v + (v >> 4)) & mask3
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # v = (v * 0x0101010101010101) >> 56
    imul %r11, %rax
    shr $56, %rax

    # store count
    mov %rax, (%rdx)

    # advance pointers and decrement
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jne .Lloop

    ret

    .size popcount, .-popcount
