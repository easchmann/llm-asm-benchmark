/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: n -> %rdi, a -> %rsi, counts -> %rdx
 *
 * For each i: counts[i] = number of 1-bits in a[i]   (0 .. 64)
 *
 * Method (AVX2, 4 elements per iteration):
 *   For each 64-bit element we compute the popcount of each byte with a
 *   nibble LUT (vpshufb), then vpsadbw adds the 8 byte results of each
 *   64-bit lane into one 64-bit result, which is stored to counts.
 *   The remaining (< 4) elements are done with plain integer SWAR
 *   popcount (no POPCNT instruction required).
 */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        vmovdqa  .Llut(%rip), %ymm3       /* nibble -> popcount table (both lanes) */
        vmovdqa  .Lnib(%rip), %ymm1       /* 0x0f in every byte */
        vpxor    %ymm4, %ymm4, %ymm4

        cmpq     $4, %rdi
        jl       .Ltail

        .p2align 4
.Lloop:
        vmovdqu  (%rsi), %ymm0            /* a[i .. i+3] */

        vpsrlq   $4, %ymm0, %ymm2         /* each byte holds the high nibble (low 4 bits) */
        vpand    %ymm1, %ymm2, %ymm2
        vpand    %ymm1, %ymm0, %ymm0      /* low nibbles */

        vpshufb  %ymm3, %ymm0, %ymm0      /* popcount of every low nibble  */
        vpshufb  %ymm3, %ymm2, %ymm2      /* popcount of every high nibble */
        vpaddb   %ymm2, %ymm0, %ymm0      /* popcount of every byte */

        vpsadbw  %ymm4, %ymm0, %ymm0      /* sum of 8 bytes per 64-bit lane */
        vmovdqu  %ymm0, (%rdx)            /* counts[i .. i+3] */

        addq     $32, %rsi
        addq     $32, %rdx
        subq     $4, %rdi
        cmpq     $4, %rdi
        jge      .Lloop

        /* at most 3 elements left */
.Ltail:
        testq    %rdi, %rdi
        jle      .Ldone

        movabs   $0x5555555555555555, %r8
        movabs   $0x3333333333333333, %r9
        movabs   $0x0f0f0f0f0f0f0f0f, %r10
        movabs   $0x0101010101010101, %r11

.Ltail_loop:
        movq     (%rsi), %rax             /* x = a[i] */

        movq     %rax, %rcx               /* x - ((x >> 1) & 0x5555..) -> 2-bit sums */
        shrq     $1, %rcx
        andq     %r8, %rcx
        subq     %rcx, %rax

        movq     %rax, %rcx               /* (x & 0x3333..) + ((x >> 2) & 0x3333..) */
        shrq     $2, %rcx
        andq     %r9, %rcx
        andq     %r9, %rax
        addq     %rcx, %rax               /* 4-bit sums */

        movq     %rax, %rcx               /* (x + (x >> 4)) & 0x0f0f.. */
        shrq     $4, %rcx
        addq     %rcx, %rax
        andq     %r10, %rax               /* byte sums (0..8 each) */

        imulq    %r11, %rax               /* total in the top byte */
        shrq     $56, %rax

        movq     %rax, (%rdx)
        addq     $8, %rsi
        addq     $8, %rdx
        decq     %rdi
        jnz      .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Llut:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .p2align 5
.Lnib:
        .fill 32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
