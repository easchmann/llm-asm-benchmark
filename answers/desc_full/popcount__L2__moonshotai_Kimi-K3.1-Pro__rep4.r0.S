    .section .rodata
    .p2align 5
.Lnibble_mask:
    .fill 32, 1, 0x0f
.Lpopcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts

    cmpq    $4, %rdi
    jl      .Ltail

    vmovdqa .Lnibble_mask(%rip), %ymm3
    vmovdqa .Lpopcount_lut(%rip), %ymm4
    vpxor   %ymm5, %ymm5, %ymm5

    .p2align 4
.Lvector_loop:
    # Process four 64-bit elements at once.
    vmovdqu (%rsi), %ymm0

    # Split each byte into its low and high nibbles.
    vpand   %ymm3, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm3, %ymm0, %ymm0

    # Look up the population count of each nibble.
    vpshufb %ymm1, %ymm4, %ymm1
    vpshufb %ymm0, %ymm4, %ymm0
    vpaddb  %ymm0, %ymm1, %ymm0

    # Sum each group of eight byte counts, producing four qword counts.
    vpsadbw %ymm5, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Ltail:
    testq   %rdi, %rdi
    jz      .Ldone

    # Constants for the scalar SWAR population count.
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
    andq    %r9, %rax
    shrq    $2, %rcx
    andq    %r9, %rcx
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax

    imulq   %r11, %rax
    shrq    $56, %rax
    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
