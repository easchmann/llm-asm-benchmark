.section .text
.globl popcount
.type popcount, @function
.align 16
popcount:
    /* Load constant masks into caller-saved registers */
    movabs $0x5555555555555555, %r8   /* 0101... */
    movabs $0x3333333333333333, %r9   /* 0011... */
    movabs $0x0f0f0f0f0f0f0f0f, %r10  /* 00001111... */
    movabs $0x0101010101010101, %r11  /* multiplier */

.p2align 4
.Lloop:
    test %rdi, %rdi
    jz .Lend

    /* Load 64-bit element */
    mov (%rsi), %rax

    /* Step 1: 2-bit counts */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4-bit counts */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    /* Step 3: 8-bit counts */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Sum bytes into top byte */
    imul %r11, %rax
    shr $56, %rax

    /* Store result */
    mov %rax, (%rdx)

    /* Advance pointers and decrement counter */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

.Lend:
    ret
.size popcount, .-popcount
