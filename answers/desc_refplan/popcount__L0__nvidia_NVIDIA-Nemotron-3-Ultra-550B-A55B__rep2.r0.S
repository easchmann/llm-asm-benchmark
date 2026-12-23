.section .text
.globl popcount
.type popcount, @function
.p2align 4
popcount:
    /* Load constants once */
    movabs $0x5555555555555555, %r8    /* mask for 2-bit counts */
    movabs $0x3333333333333333, %r9    /* mask for 4-bit counts */
    movabs $0x0F0F0F0F0F0F0F0F, %r10   /* mask for 8-bit counts */
    movabs $0x0101010101010101, %r11   /* multiplier for horizontal sum */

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
    and %r9, %rax
    shr $2, %rcx
    and %r9, %rcx
    add %rcx, %rax

    /* Step 3: 8-bit counts: v = (v + (v >> 4)) & 0x0F0F... */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Horizontal sum of bytes: v = (v * 0x0101...) >> 56 */
    mov %rdx, %rcx          /* save counts pointer (rdx) to rcx */
    mul %r11                /* unsigned multiply: rdx:rax = rax * r11 */
    shr $56, %rax           /* isolate top byte of low 64 bits (total count) */
    mov %rcx, %rdx          /* restore counts pointer */

    /* Store result to counts */
    mov %rax, (%rdx)

    /* Advance pointers and decrement counter */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

    ret

.size popcount, .-popcount
