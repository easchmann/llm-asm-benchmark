/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = popcount(a[i]) for 0 <= i < n.
 *
 * Strategy:
 *   - Main loop processes 4 x 64-bit elements at a time with AVX2,
 *     using the classic SWAR popcount reduction:
 *         x = x - ((x >> 1) & 0x5555...)
 *         x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
 *         x = (x + (x >> 4)) & 0x0f0f...
 *       At this point each byte holds the count of its byte's 8 bits.
 *       VPSADBW (which internally works on 64-bit chunks and leaves
 *       the 16-bit byte-sum in the low bits of each 64-bit lane)
 *       then yields the final popcount of each lane, so the result
 *       can be stored directly.
 *   - Remaining 1..3 elements are handled with the same SWAR sequence
 *       in scalar registers, using IMUL by 0x0101...01 and shifting
 *       out the high byte for the final accumulation.
 *   - No POPCNT instruction is used (it is neither SSE2/AVX nor AVX2).
 */

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        /* %rdi = n, %rsi = a, %rdx = counts */

        vpxor   %ymm5, %ymm5, %ymm5          /* zero for VPSADBW */
        vmovdqa .Lm55(%rip), %ymm2
        vmovdqa .Lm33(%rip), %ymm3
        vmovdqa .Lm0f(%rip), %ymm4

.Lloop:
        cmpq    $4, %rdi
        jb      .Ltail

        vmovdqu (%rsi), %ymm0                /* 4 x uint64 elements */

        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm2, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0          /* 2-bit counts */

        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1
        vpand   %ymm3, %ymm0, %ymm0
        vpaddq  %ymm1, %ymm0, %ymm0          /* 4-bit counts */

        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm4, %ymm0, %ymm0          /* byte counts (0..8) */

        vpsadbw %ymm5, %ymm0, %ymm0          /* per-64-bit byte sum  */
        vmovdqu %ymm0, (%rdx)                /* = popcount per lane  */

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        ja      .Lloop

.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
        movabsq $0x5555555555555555, %rcx
        movabsq $0x3333333333333333, %r8
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        movabsq $0x0101010101010101, %r10
.Ltail_loop:
        movq    (%rsi), %rax
        movq    %rax, %r11
        shrq    $1, %r11
        andq    %rcx, %r11
        subq    %r11, %rax                   /* 2-bit counts */

        movq    %rax, %r11
        shrq    $2, %r11
        andq    %r8, %r11
        andq    %r8, %rax
        addq    %r11, %rax                   /* 4-bit counts */

        movq    %rax, %r11
        shrq    $4, %r11
        addq    %r11, %rax                   /* x + (x >> 4) */
        andq    %r9, %rax                    /* byte counts in bytes */

        imulq   %r10, %rax                   /* fold bytes upward */
        shrq    $56, %rax                    /* top byte = popcount */

        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.Lm55:  .quad   0x5555555555555555, 0x5555555555555555
        .quad   0x5555555555555555, 0x5555555555555555
.Lm33:  .quad   0x3333333333333333, 0x3333333333333333
        .quad   0x3333333333333333, 0x3333333333333333
.Lm0f:  .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

        .section .note.GNU-stack,"",@progbits
