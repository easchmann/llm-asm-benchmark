    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    xorl    %eax, %eax
    movq    %rdi, %r8
    andq    $-4, %r8
    testq   %r8, %r8
    je      .Lscalar_tail

    vmovdqa .Lnibble_mask(%rip), %ymm4
    vmovdqa .Lnibble_counts(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6

.Lvector_loop:
    vmovdqu (%rsi,%rax,8), %ymm0

    vpand   %ymm4, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2

    vpshufb %ymm1, %ymm5, %ymm1
    vpshufb %ymm2, %ymm5, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm3
    vpsadbw %ymm6, %ymm3, %ymm3

    vmovdqu %ymm3, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvector_loop

.Lscalar_tail:
    cmpq    %rdi, %rax
    jge     .Ldone

    movq    (%rsi,%rax,8), %r9

    movq    %r9, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %r9

    movq    %r9, %r10
    shrq    $2, %r10
    movabsq $0x3333333333333333, %r11
    andq    %r11, %r9
    andq    %r11, %r10
    addq    %r10, %r9

    movq    %r9, %r10
    shrq    $4, %r10
    addq    %r10, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    andq    %r11, %r9

    movabsq $0x0101010101010101, %r11
    imulq   %r11, %r9
    shrq    $56, %r9

    movq    %r9, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_mask:
    .fill 32, 1, 0x0f
.Lnibble_counts:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
