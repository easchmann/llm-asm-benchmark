/*
 * popcount.S — void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64, GNU assembler, AT&T syntax.
 *
 * Args:  rdi = n  (n >= 1)
 *        rsi = a      (n x 64-bit values)
 *        rdx = counts (n x 64-bit results, output only)
 *
 * For every a[i]:  counts[i] = popcount(a[i]).
 *
 * Main loop: AVX2, 4 qwords per iteration, classic SWAR bit-count
 *            (no popcnt instruction, no AVX-512).
 * Tail:      plain 64-bit SWAR for the remaining n & 3 elements.
 *
 * Assemble:  as --64 -o popcount.o popcount.S
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        /* rdi = n, rsi = a, rdx = counts */

        movq    %rdi, %rcx
        shrq    $2, %rcx            /* number of 4-element groups      */
        movq    %rdi, %r8
        andq    $3, %r8             /* leftover elements               */

        /* Load SWAR masks once. */
        vmovdqa .LM1(%rip),  %ymm8
        vmovdqa .LM2(%rip),  %ymm9
        vmovdqa .LM4(%rip),  %ymm10
        vmovdqa .LM8(%rip),  %ymm11
        vmovdqa .LM16(%rip), %ymm12
        vmovdqa .LM32(%rip), %ymm13

        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0

        /* x = x - ((x >> 1) & 0x5555...)   2-bit fields hold 2-bit counts */
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm8, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...)   nibble counts */
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm9, %ymm1, %ymm1
        vpand   %ymm9, %ymm0, %ymm2
        vpaddq  %ymm1, %ymm2, %ymm0

        /* x = (x + (x >> 4)) & 0x0F0F...   byte counts, each byte <= 8 */
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm10, %ymm0, %ymm0

        /* x = (x + (x >> 8)) & 0x00FF...   pairwise byte sums */
        vpsrlq  $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm11, %ymm0, %ymm0

        /* x = (x + (x >> 16)) & 0x0000FFFF...   32-bit partial sums */
        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm12, %ymm0, %ymm0

        /* x = (x + (x >> 32)) & 0x00000000FFFFFFFF   full count per qword */
        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm13, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jne     .Lloop

.Ltail:
        testq   %r8, %r8
        je      .Ldone

        movabsq $0x5555555555555555, %r9
        movabsq $0x3333333333333333, %r10
        movabsq $0x0F0F0F0F0F0F0F0F, %r11
        movabsq $0x0101010101010101, %rdi

        .p2align 4
.Lscalar:
        movq    (%rsi), %rax

        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r9, %rcx
        subq    %rcx, %rax          /* 2-bit popcounts */

        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r10, %rax
        andq    %r10, %rcx
        addq    %rcx, %rax          /* nibble popcounts */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r11, %rax          /* byte popcounts, every byte <= 8 */

        imulq   %rdi, %rax          /* accumulate bytes into top byte  */
        shrq    $56, %rax           /* total popcount (0..64)          */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

/* ------------------------------------------------------------------ */
        .section .rodata
        .p2align 5
.LM1:
        .quad 0x5555555555555555, 0x5555555555555555
        .quad 0x5555555555555555, 0x5555555555555555
.LM2:
        .quad 0x3333333333333333, 0x3333333333333333
        .quad 0x3333333333333333, 0x3333333333333333
.LM4:
        .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
        .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
.LM8:
        .quad 0x00FF00FF00FF00FF, 0x00FF00FF00FF00FF
        .quad 0x00FF00FF00FF00FF, 0x00FF00FF00FF00FF
.LM16:
        .quad 0x0000FFFF0000FFFF, 0x0000FFFF0000FFFF
        .quad 0x0000FFFF0000FFFF, 0x0000FFFF0000FFFF
.LM32:
        .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
        .quad 0x00000000FFFFFFFF, 0x00000000FFFFFFFF
