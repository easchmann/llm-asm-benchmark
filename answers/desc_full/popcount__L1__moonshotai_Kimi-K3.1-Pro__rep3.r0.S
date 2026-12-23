        .section .rodata
        .p2align 5
.Lpopcount_lut:
        /* Two copies, one for each 128-bit VPSHUFB lane. */
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lpopcount_nibble_mask:
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        /* rdi = n, rsi = a, rdx = counts */

        cmpq    $4, %rdi
        jb      .Lscalar

        vmovdqa .Lpopcount_nibble_mask(%rip), %ymm2
        vmovdqa .Lpopcount_lut(%rip), %ymm3
        vpxor   %ymm4, %ymm4, %ymm4

        /* Process four 64-bit elements per iteration. */
.Lvector_loop:
        vmovdqu (%rsi), %ymm0

        /* Split each byte into its low and high nibbles. */
        vpsrlw  $4, %ymm0, %ymm1
        vpand   %ymm2, %ymm0, %ymm0
        vpand   %ymm2, %ymm1, %ymm1

        /* Look up the population count of each nibble. */
        vpshufb %ymm0, %ymm3, %ymm0
        vpshufb %ymm1, %ymm3, %ymm1
        vpaddb  %ymm1, %ymm0, %ymm0

        /* Sum each group of eight byte counts into one quadword. */
        vpsadbw %ymm4, %ymm0, %ymm0
        vmovdqu %ymm0, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvector_loop

        testq   %rdi, %rdi
        je      .Lreturn

        /* Scalar SWAR implementation for the remaining one to three items. */
.Lscalar:
        movabsq $0x5555555555555555, %r8
        movabsq $0x3333333333333333, %r9
        movabsq $0x0f0f0f0f0f0f0f0f, %r10
        movabsq $0x0101010101010101, %r11

.Lscalar_loop:
        movq    (%rsi), %rax

        movq    %rax, %rcx
        shrq    $1, %rcx
        andq    %r8, %rcx
        subq    %rcx, %rax

        movq    %rax, %rcx
        shrq    $2, %rcx
        andq    %r9, %rcx
        andq    %r9, %rax
        addq    %rcx, %rax

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax

        /* The high byte of the product is the sum of all eight bytes. */
        imulq   %r11, %rax
        shrq    $56, %rax
        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lscalar_loop

.Lreturn:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
