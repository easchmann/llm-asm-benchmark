.text
.globl popcount
.type popcount, @function
popcount:
    cmpq    $4, %rdi
    jl      .Lscalar

    vmovdqa .Llookup(%rip), %ymm0
    vmovdqa .Lnibble_mask(%rip), %ymm1
    vpxor   %ymm4, %ymm4, %ymm4

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi), %ymm2

    /* Split each byte into its low and high nibbles. */
    vpand   %ymm1, %ymm2, %ymm3
    vpsrlw  $4, %ymm2, %ymm2
    vpand   %ymm1, %ymm2, %ymm2

    /* Look up the population count of each nibble. */
    vpshufb %ymm3, %ymm0, %ymm3
    vpshufb %ymm2, %ymm0, %ymm2
    vpaddb  %ymm3, %ymm2, %ymm2

    /* Sum each group of eight byte counts into one 64-bit lane. */
    vpsadbw %ymm4, %ymm2, %ymm2
    vmovdqu %ymm2, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lscalar:
    testq   %rdi, %rdi
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    movq    (%rsi), %rax
    xorl    %ecx, %ecx
    testq   %rax, %rax
    jz      .Lstore_count

.Lclear_bit:
    movq    %rax, %r8
    subq    $1, %r8
    incq    %rcx
    andq    %r8, %rax
    jne     .Lclear_bit

.Lstore_count:
    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size popcount, .-popcount

.section .rodata
    .p2align 5
.Llookup:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
    .fill 32, 1, 0x0f

.section .note.GNU-stack,"",@progbits
