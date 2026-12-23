.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load SWAR constants into caller‑saved registers */
    movabs $0x5555555555555555, %r8      /* 0101… */
    movabs $0x3333333333333333, %r9      /* 0011… */
    movabs $0x0F0F0F0F0F0F0F0F, %r10     /* 00001111… */
    movabs $0x0101010101010101, %r11     /* multiplier */

    /* n >= 1, so enter the loop directly */
.Lloop:
    /* Load 64‑bit element */
    mov (%rsi), %rax

    /* Step 1: 2‑bit counts */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4‑bit counts */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    /* Step 3: 8‑bit counts (per byte) */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Sum bytes via multiply, extract top byte */
    imul %r11, %rax          /* Low 64 bits of product in %rax */
    shr $56, %rax            /* Total popcount in low byte */

    /* Store result */
    mov %rax, (%rdx)

    /* Advance pointers */
    add $8, %rsi
    add $8, %rdx

    /* Decrement count and loop if more elements */
    dec %rdi
    jnz .Lloop

    ret
.size popcount, .-popcount
