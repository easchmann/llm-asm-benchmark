    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rcx = number of four-element vectors, rdi = scalar remainder
    movq    %rdi, %rcx
    shrq    $2, %rcx
    andq    $3, %rdi
    testq   %rcx, %rcx
    jz      .Ltail_setup

    # AVX2 nibble-lookup popcount, four unsigned longs per iteration.
    vpxor       %ymm0, %ymm0, %ymm0
    vmovdqa     .Lnibble_mask(%rip), %ymm1
    vmovdqa     .Lpopcount_lut(%rip), %ymm2

    .p2align 4
.Lvector_loop:
    vmovdqu     (%rsi), %ymm3

    # Split each byte into its low and high nibbles.
    vpand       %ymm1, %ymm3, %ymm4
    vpsrlw      $4, %ymm3, %ymm3
    vpand       %ymm1, %ymm3, %ymm3

    # Look up the population count of each nibble.
    vpshufb     %ymm4, %ymm2, %ymm5
    vpshufb     %ymm3, %ymm2, %ymm3
    vpaddb      %ymm3, %ymm5, %ymm3

    # Sum each group of eight byte counts into one 64-bit count.
    vpsadbw     %ymm0, %ymm3, %ymm3
    vmovdqu     %ymm3, (%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    decq        %rcx
    jnz         .Lvector_loop

.Ltail_setup:
    testq       %rdi, %rdi
    jz          .Ldone

    movabsq     $0x5555555555555555, %r9
    movabsq     $0x3333333333333333, %r10
    movabsq     $0x0f0f0f0f0f0f0f0f, %r11

    .p2align 4
.Lscalar_loop:
    movq        (%rsi), %rax

    # SWAR population count for one 64-bit element.
    movq        %rax, %r8
    shrq        $1, %r8
    andq        %r9, %r8
    subq        %r8, %rax

    movq        %rax, %r8
    andq        %r10, %rax
    shrq        $2, %r8
    andq        %r10, %r8
    addq        %r8, %rax

    movq        %rax, %r8
    shrq        $4, %r8
    addq        %r8, %rax
    andq        %r11, %rax

    movabsq     $0x0101010101010101, %r8
    imulq       %r8, %rax
    shrq        $56, %rax

    movq        %rax, (%rdx)
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f

.Lpopcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
