/*
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * System V AMD64: n in %rdi, a in %rsi, counts in %rdx.
 *
 * Implementation: classic SWAR (parallel within a register) popcount.
 *
 * NOTE: the plan's last step used the one-operand form "imulq %r11",
 * which writes the 128-bit product into %rdx:%rax and would destroy the
 * counts pointer held in %rdx.  Fixed by using the two-operand form
 * "imulq %r11, %rax", which only updates %rax (%rdx is untouched).
 */

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    /* Constants (loaded once, before the loop). */
    movabsq $0x5555555555555555, %r8    /* bits 0 of each 2-bit field  */
    movabsq $0x3333333333333333, %r9    /* 4-bit field mask            */
    movabsq $0x0F0F0F0F0F0F0F0F, %r10   /* 8-bit field mask            */
    movabsq $0x0101010101010101, %r11   /* horizontal-sum multiplier   */

    /* n >= 1 by contract, but the guard costs almost nothing. */
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movq    (%rsi), %rax                /* v = a[i] */

    /* v = v - ((v >> 1) & 0x5555...)              -> 2-bit counts */
    movq    %rax, %rcx
    shrq    $1, %rcx                    /* all shifts are logical (unsigned) */
    andq    %r8, %rcx
    subq    %rcx, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) -> 4-bit counts */
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax

    /* v = (v + (v >> 4)) & 0x0F0F...               -> 8-bit counts */
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    /* v = (v * 0x0101...) >> 56                    -> total in top byte */
    imulq   %r11, %rax                  /* low 64 bits of the product; %rdx kept */
    shrq    $56, %rax                   /* unsigned -> total (0..64) */

    movq    %rax, (%rdx)                /* counts[i] = total (64-bit store) */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
