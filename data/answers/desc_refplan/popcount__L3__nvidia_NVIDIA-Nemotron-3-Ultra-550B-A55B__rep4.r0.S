.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Load constants into caller-saved registers */
    movq $0x5555555555555555, %r8
    movq $0x3333333333333333, %r9
    movq $0x0F0F0F0F0F0F0F0F, %r10
    movq $0x0101010101010101, %r11

    /* Check for n == 0 (spec says n >= 1, but safe to handle) */
    testq %rdi, %rdi
    jz .Lreturn

.Lloop:
    /* Load 64-bit element from a */
    movq (%rsi), %rax

    /* Step 1: 2-bit counts
     * v = v - ((v >> 1) & 0x5555555555555555) */
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    /* Step 2: 4-bit counts
     * v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) */
    movq %rax, %rcx
    shrq $2, %rcx
    andq %r9, %rcx
    andq %r9, %rax
    addq %rcx, %rax

    /* Step 3: 8-bit counts (per byte)
     * v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F */
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    /* Step 4: Sum bytes into top byte
     * v = (v * 0x0101010101010101) >> 56 */
    imulq %r11, %rax
    shrq $56, %rax

    /* Store 64-bit count to counts */
    movq %rax, (%rdx)

    /* Advance pointers and loop */
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lloop

.Lreturn:
    ret

.size popcount, .-popcount
