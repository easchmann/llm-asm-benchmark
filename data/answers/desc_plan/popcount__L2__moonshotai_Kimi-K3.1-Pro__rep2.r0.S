    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    /* m = n & ~3, r = n & 3. */
    movq    %rdi, %rax
    andq    $-4, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    /* End of the portion handled by the vector loop. */
    leaq    (%rsi,%rax,8), %r8
    testq   %rax, %rax
    je      .Ltail_check

    vmovdqa .Lnibble_popcounts(%rip), %ymm0
    vmovdqa .Lbyte_mask_0f(%rip), %ymm1
    vpxor   %ymm7, %ymm7, %ymm7

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi), %ymm2

    /* Split every byte into its low and high nibbles. */
    vpand   %ymm1, %ymm2, %ymm3
    vpsrlw  $4, %ymm2, %ymm4
    vpand   %ymm1, %ymm4, %ymm4

    /* Look up and add the popcounts of both nibbles. */
    vpshufb %ymm3, %ymm0, %ymm5
    vpshufb %ymm4, %ymm0, %ymm6
    vpaddb  %ymm6, %ymm5, %ymm6

    /* Sum each group of eight byte counts into one 64-bit count. */
    vpsadbw %ymm7, %ymm6, %ymm8
    vmovdqu %ymm8, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    cmpq    %r8, %rsi
    jne     .Lvector_loop

.Ltail_check:
    testq   %rcx, %rcx
    je      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rax
    xorl    %r8d, %r8d
    testq   %rax, %rax
    je      .Lscalar_store

    /* Repeatedly clear the least significant set bit. */
.Lscalar_bits:
    leaq    -1(%rax), %r9
    incq    %r8
    andq    %r9, %rax
    jne     .Lscalar_bits

.Lscalar_store:
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_popcounts:
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4
.Lbyte_mask_0f:
    .fill   32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
