.text
.globl popcount
.type popcount, @function
popcount:
    /* Load constant masks and multiplier into caller-saved registers */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    test %rdi, %rdi
    jz .Lend

    /* Load 64-bit element from a */
    mov (%rsi), %rax

    /* Step 1: 2-bit population counts */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4-bit population counts */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    /* Step 3: 8-bit population counts (per byte) */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Sum the 8 bytes via multiply and shift */
    imul %r11, %rax
    shr $56, %rax

    /* Store 64-bit count to counts */
    mov %rax, (%rdx)

    /* Advance pointers and decrement counter */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

.Lend:
    ret

.size popcount, .-popcount
