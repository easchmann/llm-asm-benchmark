    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    /* System V: n = rdi, a = rsi, counts = rdx.
       rdi counts down; rsi and rdx advance 8 bytes per element.
       rax = current value, rcx = temp, r8-r11 = constant masks. */
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

    /* n >= 1, so a do-while loop is safe. */
.Lloop:
    movq    (%rsi), %rax            /* v = a[i]                     */

    /* v = v - ((v >> 1) & 0x5555...)       (2-bit partial counts) */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...)  (4-bit counts) */
    movq    %rax, %rcx
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F...       (8-bit counts) */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    /* top byte of v * 0x0101... is the total popcount (0..64) */
    imulq   %r11, %rax              /* low 64 bits of the product   */
    shrq    $56, %rax

    movq    %rax, (%rdx)            /* counts[i] = popcount         */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lloop

    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
