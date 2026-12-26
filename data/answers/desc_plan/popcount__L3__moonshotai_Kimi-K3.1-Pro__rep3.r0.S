    .section .rodata
    .p2align 5
.Lmask_0f:
    .rept 32
    .byte 0x0f
    .endr
.Lnibble_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .text
    .globl popcount
    .type popcount, @function
popcount:
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                # vector_end = n & ~3
    testq   %r8, %r8
    je      .Lscalar_test

    vpxor   %ymm4, %ymm4, %ymm4
    vmovdqa .Lmask_0f(%rip), %ymm5
    vmovdqa .Lnibble_lut(%rip), %ymm6

.Lvector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0

    # Low and high nibbles of every input byte.
    vpand   %ymm5, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2

    # Look up both nibble popcounts and sum them bytewise.
    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1

    # Each eight-byte sum is one 64-bit element's popcount.
    vpsadbw %ymm4, %ymm1, %ymm3
    vmovdqu %ymm3, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

.Lscalar_test:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    # x -= (x >> 1) & 0x5555555555555555
    movq    %rax, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %rax

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movq    %rax, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %r10
    andq    %r11, %rax
    addq    %r10, %rax

    # x = (x + (x >> 4)) & 0x0f0f...
    movq    %rax, %r10
    shrq    $4, %r10
    addq    %r10, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    andq    %r11, %rax

    # Sum the eight byte counts into the high byte.
    movabsq $0x0101010101010101, %r11
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
