    .section .rodata
    .p2align 5
.Lpopcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .p2align 5
.Lpopcount_nibble_mask:
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f
    .long 0x0f0f0f0f

    .text
    .globl popcount
    .type popcount, @function
popcount:
    # Arguments: rdi = n, rsi = a, rdx = counts.
    # Process four 64-bit elements per AVX2 iteration.
    movq    %rdi, %r8
    shrq    $2, %r8                 # Number of four-element groups.
    andl    $3, %edi                # Number of scalar tail elements.
    testq   %r8, %r8
    je      .Ltail

    vmovdqa .Lpopcount_lut(%rip), %ymm3
    vmovdqa .Lpopcount_nibble_mask(%rip), %ymm2
    vpxor   %ymm4, %ymm4, %ymm4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    # Split every byte into its low and high nibbles.
    vpand   %ymm2, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm2, %ymm0, %ymm0

    # Look up both nibble population counts, then add them bytewise.
    vpshufb %ymm1, %ymm3, %ymm1
    vpshufb %ymm0, %ymm3, %ymm0
    vpaddb  %ymm1, %ymm0, %ymm0

    # Sum each group of eight byte counts into one 64-bit result.
    vpsadbw %ymm4, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r8
    jne     .Lvector_loop

.Ltail:
    testq   %rdi, %rdi
    je      .Ldone

.Lscalar_element:
    movq    (%rsi), %r8
    xorl    %eax, %eax
    testq   %r8, %r8
    je      .Lscalar_store

.Lscalar_bits:
    leaq    -1(%r8), %r9
    andq    %r9, %r8               # Clear the lowest set bit.
    incq    %rax
    testq   %r8, %r8
    jne     .Lscalar_bits

.Lscalar_store:
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_element

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
