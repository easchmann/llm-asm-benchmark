/* popcount: count set bits in each element of an array */
    .globl popcount
    .text

popcount:
    /* System V: rdi = n, rsi = a, rdx = counts */
    /* Preserve only caller-saved registers; all used are caller-saved */

    /* Load constants into registers */
    movabs $0x5555555555555555, %r8   /* mask for 2-bit groups */
    movabs $0x3333333333333333, %r9   /* mask for 4-bit groups */
    movabs $0x0F0F0F0F0F0F0F0F, %r10  /* mask for 8-bit groups */
    movabs $0x0101010101010101, %r11  /* multiplier for byte-wise sum */

.Lloop:
    test %rdi, %rdi
    jz .Ldone

    /* Load current value */
    movq (%rsi), %rax

    /* v = v - ((v >> 1) & 0x5555...) */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F... */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* v = (v * 0x0101...) >> 56 */
    imulq %r11, %rax
    shrq $56, %rax

    /* store result */
    movq %rax, (%rdx)

    /* advance pointers and decrement counter */
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Ldone:
    ret
