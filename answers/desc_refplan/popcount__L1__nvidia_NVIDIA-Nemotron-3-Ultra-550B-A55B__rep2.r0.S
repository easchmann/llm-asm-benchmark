.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants into caller-saved registers */
    movabs $0x5555555555555555, %r8   /* mask for 2-bit sums */
    movabs $0x3333333333333333, %r9   /* mask for 4-bit sums */
    movabs $0x0F0F0F0F0F0F0F0F, %r10  /* mask for 8-bit sums */
    movabs $0x0101010101010101, %r11  /* multiplier for horizontal sum */

.Lloop:
    /* Load 64-bit element from a */
    mov (%rsi), %rax

    /* Step 1: 2-bit counts: v = v - ((v >> 1) & 0x5555...) */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4-bit counts: v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    /* Step 3: 8-bit counts: v = (v + (v >> 4)) & 0x0F0F... */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Horizontal sum of bytes: v = (v * 0x0101...) >> 56 */
    imul %r11, %rax
    shr $56, %rax

    /* Store result to counts */
    mov %rax, (%rdx)

    /* Advance pointers and decrement counter */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

    ret
.size popcount, .-popcount
