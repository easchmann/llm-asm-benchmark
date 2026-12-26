/* popcount.S - popcount for an array of unsigned long using SWAR bit counting */

.globl popcount
popcount:
    /* System V: rdi = n, rsi = a, rdx = counts */
    
    /* Load constants into usable registers */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    /* Loop over all elements */
.Lloop:
    test %rdi, %rdi           /* if n == 0, done */
    jz .Lend

    /* Load current value */
    movq (%rsi), %rax         /* v = a[i] */

    /* Step 1: reduce to 2-bit counts */
    movq %rax, %rcx
    shrq $1, %rcx             /* v >> 1 */
    andq %r8, %rcx            /* & 0x5555... */
    subq %rcx, %rax           /* v = v - ((v>>1) & 0x5555...) */

    /* Step 2: reduce to 4-bit counts */
    movq %rax, %rcx
    andq %r9, %rax            /* v & 0x3333... */
    shrq $2, %rcx             /* v >> 2 */
    andq %r9, %rcx            /* & 0x3333... */
    addq %rcx, %rax           /* v = (v & 0x3333...) + ((v>>2) & 0x3333...) */

    /* Step 3: reduce to 8-bit counts */
    movq %rax, %rcx
    shrq $4, %rcx             /* v >> 4 */
    addq %rcx, %rax           /* v + (v >> 4) */
    andq %r10, %rax           /* & 0x0F0F... */

    /* Step 4: multiply and shift to get total count */
    imulq %r11, %rax          /* v * 0x0101... */
    shrq $56, %rax            /* top byte = total count */

    /* Store result */
    movq %rax, (%rdx)

    /* Advance pointers and decrement counter */
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp .Lloop

.Lend:
    ret
