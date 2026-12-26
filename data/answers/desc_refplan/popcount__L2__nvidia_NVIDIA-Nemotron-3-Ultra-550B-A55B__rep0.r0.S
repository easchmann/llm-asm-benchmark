.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constant masks and multiplier into caller-saved registers */
    movq $0x5555555555555555, %r8     /* mask for 2-bit sums */
    movq $0x3333333333333333, %r9     /* mask for 4-bit sums */
    movq $0x0F0F0F0F0F0F0F0F, %r10    /* mask for 8-bit sums */
    movq $0x0101010101010101, %r11    /* multiplier for horizontal sum */

.Lloop:
    /* Load 64-bit element from a */
    movq (%rsi), %rax

    /* Step 1: 2-bit population counts
     * v = v - ((v >> 1) & 0x5555...) */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* Step 2: 4-bit population counts
     * v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rax
    andq %r9, %rcx
    addq %rcx, %rax

    /* Step 3: 8-bit population counts
     * v = (v + (v >> 4)) & 0x0F0F... */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* Step 4: Sum the 8 bytes into the top byte
     * v = (v * 0x0101...) >> 56 */
    imulq %r11, %rax
    shrq $56, %rax

    /* Store result to counts */
    movq %rax, (%rdx)

    /* Advance pointers and loop */
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

    ret
.size popcount, .-popcount
