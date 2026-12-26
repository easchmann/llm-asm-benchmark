/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Main loop: 4 elements per iteration using AVX2 (nibble lookup via
 * VPSHUFB, byte sums folded to 64-bit lanes with VPSADBW).
 * Tail (n mod 4): scalar SWAR popcount.
 *
 * Requires AVX2 on the executing CPU. Uses no AVX-512 and calls nothing.
 */

        .section .rodata
        .p2align 5
.Lnibble_lut:                       /* popcount of 0..15, duplicated per 128-bit lane */
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:                      /* 0x0f in every byte */
        .fill 32, 1, 0x0f

        .text
        .globl popcount
        .type popcount, @function
popcount:
        /* rdi = n, rsi = a, rdx = counts */
        testq   %rdi, %rdi
        jle     .Lret

        movq    %rdi, %rcx
        shrq    $2, %rcx            /* rcx = n / 4 vector iterations */
        movq    %rdi, %r8
        andq    $3, %r8             /* r8  = n % 4 tail elements   */
        testq   %rcx, %rcx
        jz      .Ltail_check

        vmovdqa .Lnibble_lut(%rip), %ymm4   /* ymm4 = nibble lookup table */
        vmovdqa .Lnibble_mask(%rip), %ymm3  /* ymm3 = 0x0f mask           */
        vpxor   %ymm5, %ymm5, %ymm5         /* ymm5 = zero for VPSADBW    */

.Lvec_loop:
        vmovdqu (%rsi), %ymm0               /* four 64-bit inputs         */
        vpsrlw  $4, %ymm0, %ymm1            /* shift for high nibbles     */
        vpand   %ymm3, %ymm0, %ymm0         /* low nibbles                */
        vpand   %ymm3, %ymm1, %ymm1         /* high nibbles               */
        vpshufb %ymm0, %ymm4, %ymm6         /* bit counts of low nibbles  */
        vpshufb %ymm1, %ymm4, %ymm7         /* bit counts of high nibbles */
        vpaddb  %ymm7, %ymm6, %ymm6         /* per-byte bit counts        */
        vpsadbw %ymm5, %ymm6, %ymm6         /* sum bytes into each qword  */
        vmovdqu %ymm6, (%rdx)               /* store four 64-bit counts   */

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec_loop

.Ltail_check:
        testq   %r8, %r8
        jz      .Lret

.Ltail_loop:
        movq    (%rsi), %rax

        /* x = x - ((x >> 1) & 0x5555...) */
        movq    %rax, %r9
        shrq    $1, %r9
        movabsq $0x5555555555555555, %r10
        andq    %r10, %r9
        subq    %r9, %rax

        /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
        movabsq $0x3333333333333333, %r10
        movq    %rax, %r9
        andq    %r10, %rax
        shrq    $2, %r9
        andq    %r10, %r9
        addq    %r9, %rax

        /* x = (x + (x >> 4)) & 0x0f0f... */
        movq    %rax, %r9
        shrq    $4, %r9
        addq    %r9, %rax
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        andq    %r10, %rax

        /* sum of bytes into top byte */
        movabsq $0x0101010101010101, %r10
        imulq   %r10, %rax
        shrq    $56, %rax

        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltail_loop

.Lret:
        vzeroupper
        ret
        .size popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
