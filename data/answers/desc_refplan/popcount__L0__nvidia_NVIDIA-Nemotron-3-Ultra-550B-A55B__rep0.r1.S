.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constant masks and multiplier into caller-saved registers */
    movq $0x5555555555555555, %r8    /* mask for 2-bit counts */
    movq $0x3333333333333333, %r9    /* mask for 4-bit counts */
    movq $0x0F0F0F0F0F0F0F0F, %r10   /* mask for 8-bit counts */
    movq $0x0101010101010101, %r11   /* multiplier for horizontal sum */

    /* rdx (counts pointer) will be clobbered by mul/imul, so copy it to rcx */
    movq %rdx, %rcx

    /* Main loop: process one 64-bit element per iteration */
.Lloop:
    /* Load v = a[i] */
    movq (%rsi), %rax

    /* Step 1: v = v - ((v >> 1) & 0x5555...) */
    movq %rax, %rdx
    shrq $1, %rdx
    andq %r8, %rdx
    subq %rdx, %rax

    /* Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq %rax, %rdx
    shrq $2, %rdx
    andq %r9, %rdx
    andq %r9, %rax
    addq %rdx, %rax

    /* Step 3: v = (v + (v >> 4)) & 0x0F0F... */
    movq %rax, %rdx
    shrq $4, %rdx
    addq %rdx, %rax
    andq %r10, %rax

    /* Step 4: v = (v * 0x0101...) >> 56 */
    /* Multiply low 64 bits (imul is fine since both operands are non-negative) */
    imulq %r11, %rax
    /* Total popcount is in the top byte of RAX (bits 56-63) */
    shrq $56, %rax

    /* Store result to counts[i] */
    movq %rax, (%rcx)

    /* Advance pointers and loop */
    addq $8, %rsi
    addq $8, %rcx
    decq %rdi
    jnz .Lloop

    ret
.size popcount, .-popcount
