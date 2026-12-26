    .text
    .globl popcount
    .type popcount, @function
popcount:
    # R8 = n rounded down to a multiple of four.
    movq    %rdi, %r8
    andq    $-4, %r8
    testq   %r8, %r8
    je      .Ltail_setup

    # End of the portion processed by the vector loop.
    leaq    (%rsi,%r8,8), %r9

    vmovdqa .Lnibble_counts(%rip), %ymm3
    vmovdqa .Lnibble_mask(%rip), %ymm4
    vpxor   %ymm5, %ymm5, %ymm5

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    # Low-nibble population counts.
    vpand   %ymm4, %ymm0, %ymm1
    vpshufb %ymm1, %ymm3, %ymm1

    # High-nibble population counts.  Masking after the qword shift
    # removes bits shifted in from adjacent bytes.
    vpsrlq  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2
    vpshufb %ymm2, %ymm3, %ymm2

    # Sum the two counts for each byte, then sum each group of eight
    # byte counts into its corresponding 64-bit lane.
    vpaddb  %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1

    vmovdqu %ymm1, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    cmpq    %r9, %rsi
    jne     .Lvector_loop

.Ltail_setup:
    # RDI = n - nvec, which is between zero and three.
    subq    %r8, %rdi
    je      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rax
    xorl    %ecx, %ecx
    testq   %rax, %rax
    je      .Lscalar_store

.Lclear_bit_loop:
    leaq    -1(%rax), %r10
    incq    %rcx
    andq    %r10, %rax
    jne     .Lclear_bit_loop

.Lscalar_store:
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
.Lnibble_counts:
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4

    .p2align 5
.Lnibble_mask:
    .fill   32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
