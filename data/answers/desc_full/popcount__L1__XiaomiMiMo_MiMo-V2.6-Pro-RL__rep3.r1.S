/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: n -> %rdi, a -> %rsi, counts -> %rdx
 *
 * For each i in [0, n): counts[i] = number of 1-bits in a[i]  (0 .. 64)
 *
 * Vector path (AVX2), 4 elements / 32 bytes per iteration:
 *   count the bits of each byte with a nibble LUT (VPSHUFB), then VPSADBW
 *   sums the 8 byte results of every 64-bit lane into one 64-bit value,
 *   which is stored straight into counts[i .. i+3].
 *
 * Tail (< 4 elements): scalar SWAR popcount, so no POPCNT is required.
 *
 * NOTE on VPSHUFB encoding (AT&T syntax):
 *     vpshufb  %index, %table, %dest
 *   i.e. Intel form VPSHUFB dest, table(src1), index(src2); the table is the
 *   *first* AT&T operand, the element holding the (nibble) indices is the
 *   *second*.  The LUT is replicated in both 128-bit lanes of the YMM
 *   register, and all indices are 0..15, so no cross-lane mixing occurs.
 */

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        vmovdqa  .Llut(%rip), %ymm3        /* ymm3 = LUT: nibble 0..15 -> popcount (both lanes) */
        vmovdqa  .Lmask(%rip), %ymm1       /* ymm1 = 0x0f in every byte                        */
        vpxor    %ymm4, %ymm4, %ymm4       /* zero, for VPSADBW                                */

        cmpq     $4, %rdi
        jl       .Ltail

        .p2align 4
.Lloop:
        vmovdqu  (%rsi), %ymm0             /* ymm0 = a[i .. i+3] */

        vpsrlq   $4, %ymm0, %ymm2          /* per-lane shift: each byte now holds its high nibble in the low 4 bits */
        vpand    %ymm1, %ymm2, %ymm2       /* high nibbles */
        vpand    %ymm1, %ymm0, %ymm0       /* low  nibbles */

        /* ymm0/ymm2 carry the indices, ymm3 is the table */
        vpshufb  %ymm0, %ymm3, %ymm0       /* popcount of every low  nibble */
        vpshufb  %ymm2, %ymm3, %ymm2       /* popcount of every high nibble */
        vpaddb   %ymm2, %ymm0, %ymm0       /* popcount of every byte        */

        vpsadbw  %ymm4, %ymm0, %ymm0       /* sum of the 8 bytes of each 64-bit lane -> 64-bit result */
        vmovdqu  %ymm0, (%rdx)             /* counts[i .. i+3] */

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
        movq     (%rsi), %rax              /* x = a[i] */

        movq     %rax, %rcx                /* x - ((x >> 1) & 0x5555..) -> 2-bit sums */
        shrq     $1, %rcx
        andq     %r8, %rcx
        subq     %rcx, %rax

        movq     %rax, %rcx                /* (x & 0x3333..) + ((x >> 2) & 0x3333..) -> 4-bit sums */
        shrq     $2, %rcx
        andq     %r9, %rcx
        andq     %r9, %rax
        addq     %rcx, %rax

        movq     %rax, %rcx                /* (x + (x >> 4)) & 0x0f0f.. -> byte sums */
        shrq     $4, %rcx
        addq     %rcx, %rax
        andq     %r10, %rax

        imulq    %r11, %rax                /* total in the top byte */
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
.Lmask:
        .fill 32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
