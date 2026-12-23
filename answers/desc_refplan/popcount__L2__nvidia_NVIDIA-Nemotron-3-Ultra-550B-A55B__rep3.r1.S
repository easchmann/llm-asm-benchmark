/* popcount.S - Population count for array of 64-bit integers */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

.section .text
.globl popcount
.type popcount, @function

popcount:
    /* Arguments:
     *   rdi = n (number of elements, >= 1)
     *   rsi = a (const unsigned long *src)
     *   rdx = counts (long *dst)
     *
     * Registers used (all caller-saved):
     *   rax = current value / working register
     *   rcx = temporary
     *   r8  = mask 0x5555555555555555
     *   r9  = mask 0x3333333333333333
     *   r10 = mask 0x0F0F0F0F0F0F0F0F
     *   r11 = multiplier 0x0101010101010101
     */

    /* Load constant masks */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Lloop:
    /* Check if n == 0 */
    test %rdi, %rdi
    jz .Lend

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
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    /* Step 3: 8-bit counts (bytes): v = (v + (v >> 4)) & 0x0F0F... */
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    /* Step 4: Sum bytes via multiply: v = (v * 0x0101...) >> 56 */
    imul %r11, %rax        /* rax = low 64 bits of rax * r11 */
    shr $56, %rax          /* Extract top byte = total popcount (0..64) */

    /* Store result to counts */
    mov %rax, (%rdx)

    /* Advance pointers and decrement counter */
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lloop

.Lend:
    ret

.size popcount, .-popcount
