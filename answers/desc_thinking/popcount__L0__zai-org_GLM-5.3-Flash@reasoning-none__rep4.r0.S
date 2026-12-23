/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * Computes counts[i] = popcount(a[i]) for i = 0 .. n-1.
 *
 * Strategy:
 *   - Main loop: AVX2, 4 x 64-bit lanes per iteration. Classic SWAR
 *     algorithm, then vpsadbw against zero sums the 8 bytes of each
 *     64-bit lane, leaving the popcount (0..64) in the low 16 bits of
 *     each lane (upper bits zero), which stores directly as a long.
 *   - Tail: 0..3 remaining elements handled with scalar 64-bit SWAR.
 *
 * ABI: System V AMD64 -> n in %rdi, a in %rsi, counts in %rdx.
 * No calls, no callee-saved registers touched, no stack usage.
 */

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    endbr64
    movq    %rdi, %rax                    /* remaining element count        */

    /* SWAR masks, replicated 4 times for the 4 x 64-bit lanes */
    vmovdqa .Lm1(%rip), %ymm4             /* 0x5555555555555555 x4          */
    vmovdqa .Lm2(%rip), %ymm5             /* 0x3333333333333333 x4          */
    vmovdqa .Lm4(%rip), %ymm6             /* 0x0f0f0f0f0f0f0f0f x4          */
    vpxor   %ymm7, %ymm7, %ymm7           /* zero vector                    */

.Lvec_loop:
    cmpq    $4, %rax
    jb      .Ltail

    vmovdqu (%rsi), %ymm0
    addq    $32, %rsi

    /* x = x - ((x >> 1) & 0x5555...) : 2-bit fields hold counts 0..2 */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) : 4-bit fields 0..4 */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    /* x = (x + (x >> 4)) & 0x0f0f... : each byte holds 0..8 */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm6, %ymm0, %ymm0

    /* Sum the 8 bytes of each 64-bit lane -> lane popcount in low 16 bits */
    vpsadbw %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)
    addq    $32, %rdx

    subq    $4, %rax
    jmp     .Lvec_loop

.Ltail:
    vzeroupper
    testq   %rax, %rax
    je      .Ldone

    /* Scalar 64-bit SWAR popcount for the remaining 0..3 elements */
.Ltail_loop:
    movq    (%rsi), %r8

    /* x = x - ((x >> 1) & 0x5555555555555555) */
    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8

    /* x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333) */
    movabsq $0x3333333333333333, %r10
    movq    %r8, %r9
    shrq    $2, %r9
    andq    %r10, %r9
    andq    %r10, %r8
    addq    %r9, %r8

    /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    /* c = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %r8
    shrq    $56, %r8

    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx

    decq    %rax
    jne     .Ltail_loop

.Ldone:
    ret

    .size   popcount, .-popcount

/* ------------------------------------------------------------------ */

    .section .rodata
    .p2align 5
.Lm1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lm2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lm4:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
