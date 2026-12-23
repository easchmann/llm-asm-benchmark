/* popcount(long n, const unsigned long *a, long *counts) */
/* System V AMD64: n = rdi, a = rsi, counts = rdx */

    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lpopcount_loop:
    movq    (%rsi), %rax

    /* v -= (v >> 1) & 0x5555555555555555 */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333) */
    movq    %rax, %rcx
    andq    %r9, %rcx
    shrq    $2, %rax
    andq    %r9, %rax
    addq    %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    /* The byte counts now occupy one byte each; sum them in the top byte. */
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lpopcount_loop

    ret

    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
