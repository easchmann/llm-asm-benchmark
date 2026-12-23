.globl popcount
.type popcount, @function
popcount:
    /* System V AMD64 calling convention:
     *   rdi = n (number of elements)
     *   rsi = a (input array, const unsigned long*)
     *   rdx = counts (output array, long*)
     *
     * We use rdi as the loop counter, rsi and rdx as advancing pointers.
     * Pre-load the four 64-bit constants into caller-saved registers.
     */
    movabs $0x5555555555555555, %r8    /* mask for 2-bit fields */
    movabs $0x3333333333333333, %r9    /* mask for 4-bit fields */
    movabs $0x0F0F0F0F0F0F0F0F, %r10   /* mask for 8-bit fields */
    movabs $0x0101010101010101, %r11   /* byte-sum multiplier */

.Lloop:
    test %rdi, %rdi
    jz .Lend

    /* Load 64-bit element from a */
    mov (%rsi), %rax

    /* Step 1: 2-bit counts
     * v = v - ((v >> 1) & 0x5555555555555555)
     */
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    /* Step 2: 4-bit counts
     * v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
     */
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    /* Step 3: 8-bit counts (one per byte)
     * v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
     */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Sum all 8 bytes into the top byte, then shift down
     * v = (v * 0x0101010101010101) >> 56
     * imul gives the low 64 bits of the 128-bit product, which is sufficient.
     */
    imul %r11, %rax
    shr $56, %rax

    /* Store 64-bit count to counts */
    mov %rax, (%rdx)

    /* Advance to next element */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jmp .Lloop

.Lend:
    ret
.size popcount, .-popcount
