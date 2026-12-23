    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    xorl    %r8d, %r8d              # i = 0
    movq    %rdi, %r9
    andq    $-4, %r9                # v = n rounded down to a multiple of 4
    jz      .Ltail_test

    vmovdqa .Lbyte_mask(%rip), %ymm7
    vmovdqa .Lnibble_counts(%rip), %ymm6
    vpxor   %ymm5, %ymm5, %ymm5

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi,%r8,8), %ymm0

    # Low-nibble indices.
    vpand   %ymm7, %ymm0, %ymm1

    # High-nibble indices; the mask removes bits crossing byte boundaries.
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm7, %ymm0, %ymm0

    # Look up both nibble population counts and add them bytewise.
    vpshufb %ymm0, %ymm6, %ymm0
    vpshufb %ymm1, %ymm6, %ymm1
    vpaddb  %ymm0, %ymm1, %ymm1

    # Sum each group of eight byte counts into one 64-bit lane.
    vpsadbw %ymm5, %ymm1, %ymm2
    vmovdqu %ymm2, (%rdx,%r8,8)

    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lvector_loop

.Ltail_test:
    cmpq    %rdi, %r8
    jge     .Ldone

.Ltail_loop:
    movq    (%rsi,%r8,8), %rax
    xorl    %r10d, %r10d
    testq   %rax, %rax
    jz      .Ltail_store

.Lbit_loop:
    leaq    -1(%rax), %r11
    andq    %r11, %rax              # Clear the lowest set bit.
    incq    %r10
    testq   %rax, %rax
    jne     .Lbit_loop

.Ltail_store:
    movq    %r10, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lbyte_mask:
    .rept   32
    .byte   0x0f
    .endr
.Lnibble_counts:
    .rept   2
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4
    .endr

    .section .note.GNU-stack,"",@progbits
