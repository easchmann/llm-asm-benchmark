    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

    # Load constants into registers
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    mov (%rsi), %rax        # load v = a[i]

    # Step 1: v = v - ((v >> 1) & mask1)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: v = (v & mask2) + ((v >> 2) & mask2)
    mov %rax, %rcx
    and %r9, %rcx
    shr $2, %rax
    and %r9, %rax
    add %rcx, %rax

    # Step 3: v = (v + (v >> 4)) & mask3
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: v = (v * 0x0101...) >> 56
    mul %r11
    shr $56, %rax

    mov %rax, (%rdx)        # store counts[i] = v

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

    ret

    .size popcount, .-popcount
