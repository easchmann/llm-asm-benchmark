/* popcount(long n, const unsigned long *a, long *counts)
 *
 * rdi = n, rsi = a, rdx = counts   (System V calling convention)
 *
 * Computes the population count of every 64-bit element of a[] into counts[].
 */

    .text
    .globl popcount
    .type popcount, @function
popcount:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

.Lloop:
    movq    (%rsi), %rax            /* v = a[i] */

    movq    %rax, %rcx
    shrq    $1, %rcx                /* logical shift: top bit is not sign-extended */
    andq    %r8, %rcx
    subq    %rcx, %rax              /* 2-bit counts */

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax              /* 4-bit counts */

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax              /* 8-bit counts */

    imulq   %r11, %rax              /* 64-bit product, low 64 bits used */
    shrq    $56, %rax               /* total is the top byte (0 .. 64) */

    movq    %rax, (%rdx)            /* counts[i] = c */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop                  /* n >= 1, so the body always runs */

    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
