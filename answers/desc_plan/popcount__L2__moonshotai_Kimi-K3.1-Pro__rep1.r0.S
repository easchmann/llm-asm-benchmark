    .text
    .globl popcount
    .type popcount, @function
popcount:
    movq    %rdi, %rcx
    movq    %rdi, %r8
    shrq    $2, %rcx                # complete four-element groups
    andq    $3, %r8                 # remaining elements

    testq   %rcx, %rcx
    jz      .Lremainder

    vmovdqa .Lmask_0f(%rip), %ymm5
    vmovdqa .Lnibble_counts(%rip), %ymm6
    vpxor   %ymm7, %ymm7, %ymm7

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    # Low nibble of every byte.
    vpand   %ymm5, %ymm0, %ymm1

    # High nibble of every byte, using 16-bit shifts followed by masking.
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2

    # Look up both nibble population counts and add them bytewise.
    vpshufb %ymm1, %ymm6, %ymm3
    vpshufb %ymm2, %ymm6, %ymm4
    vpaddb  %ymm4, %ymm3, %ymm3

    # Sum each group of eight byte counts into one 64-bit result.
    vpsadbw %ymm7, %ymm3, %ymm3
    vmovdqu %ymm3, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rax
    xorl    %r9d, %r9d
    testq   %rax, %rax
    jz      .Lstore_count

.Lbit_loop:
    leaq    -1(%rax), %r10
    andq    %r10, %rax              # clear the lowest set bit
    incq    %r9
    testq   %rax, %rax
    jnz     .Lbit_loop

.Lstore_count:
    movq    %r9, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask_0f:
    .fill   32, 1, 0x0f

.Lnibble_counts:
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
