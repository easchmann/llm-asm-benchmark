    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    # Process four 64-bit elements per iteration with AVX2.
    movq    %rdi, %r8
    andq    $-4, %r8
    xorl    %ecx, %ecx
    testq   %r8, %r8
    je      .Ltail

    vmovdqa .Lnibble_mask(%rip), %ymm5
    vmovdqa .Lpopcount_lut(%rip), %ymm4
    vpxor   %ymm6, %ymm6, %ymm6

.Lvector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0

    # Split each byte into its low and high nibbles.
    vpand   %ymm5, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    # Look up the population count of each nibble.
    vpshufb %ymm1, %ymm4, %ymm1
    vpshufb %ymm0, %ymm4, %ymm0
    vpaddb  %ymm0, %ymm1, %ymm0

    # Sum each group of eight byte counts into one 64-bit count.
    vpsadbw %ymm6, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    # Constants for the scalar SWAR tail (at most three elements).
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    # x -= (x >> 1) & 0x5555...
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax

    # Convert two-bit counts to four-bit counts.
    movq    %rax, %r8
    andq    %r10, %rax
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r8, %rax

    # Convert four-bit counts to per-byte counts.
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax

    # Sum the eight byte counts; the total is in the low byte.
    movq    %rax, %r8
    shrq    $8, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $16, %r8
    addq    %r8, %rax
    movq    %rax, %r8
    shrq    $32, %r8
    addq    %r8, %rax
    andl    $127, %eax

    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_mask:
    .fill   32, 1, 0x0f
.Lpopcount_lut:
    # Repeated for both 128-bit lanes of vpshufb.
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
