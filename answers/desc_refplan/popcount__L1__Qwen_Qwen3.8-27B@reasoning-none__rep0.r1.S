    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Set up constants in r8, r9, r10, r11
    mov $0x5555555555555555, %r8
    mov $0x3333333333333333, %r9
    mov $0x0F0F0F0F0F0F0F0F, %r10
    mov $0x0101010101010101, %r11

    # rdi = n (count of elements remaining)
    # rsi = pointer to a
    # rdx = pointer to counts

.Lloop:
    mov (%rsi), %rax          # load a[i] into rax
    mov %rax, %rcx            # rcx = v

    # v = v - ((v >> 1) & mask1)  where mask1 = 0x5555...
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # v = (v & mask2) + ((v >> 2) & mask2) where mask2 = 0x3333...
    mov %rax, %rcx
    and %r9, %rcx
    shr $2, %rax
    and %r9, %rax
    add %rcx, %rax

    # v = (v + (v >> 4)) & mask3 where mask3 = 0x0F0F...
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # v = (v * 0x0101...) >> 56
    # rax:rdx = rax * r11, we want the low 64 bits in rax
    # But mul destroys rdx, so we need to save/restore rdx
    push %rdx
    mul %r11
    shr $56, %rax
    pop %rdx

    # store result
    mov %rax, (%rdx)

    # advance pointers
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jne .Lloop

    ret
    .size popcount, .-popcount
