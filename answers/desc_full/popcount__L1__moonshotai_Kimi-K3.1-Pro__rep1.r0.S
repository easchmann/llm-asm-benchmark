    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    xorl    %eax, %eax                  # element index

    # Process groups of four 64-bit elements with AVX2.
    movq    %rdi, %r8
    andq    $-4, %r8                    # end of the vectorized portion
    jz      .Ltail_test

    vmovdqa .Lmask0f(%rip), %ymm5
    vmovdqa .Lnibble_popcount(%rip), %ymm4
    vpxor   %ymm7, %ymm7, %ymm7

.Lvector_loop:
    vmovdqu (%rsi,%rax,8), %ymm0

    # Split every byte into its low and high nibbles.
    vpsrlq  $4, %ymm0, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpand   %ymm5, %ymm1, %ymm1

    # Look up each nibble's population count, independently in
    # both 128-bit lanes, and add the low/high nibble counts.
    vpshufb %ymm0, %ymm4, %ymm2
    vpshufb %ymm1, %ymm4, %ymm3
    vpaddb  %ymm3, %ymm2, %ymm0

    # Sum each group of eight byte counts, producing four qwords.
    vpsadbw %ymm7, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvector_loop

    vzeroupper

.Ltail_test:
    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar_loop:
    # Tail: repeatedly clear the least-significant set bit.
    movq    (%rsi,%rax,8), %rcx
    xorl    %r9d, %r9d
    testq   %rcx, %rcx
    jz      .Lstore_count

.Lclear_bit:
    leaq    -1(%rcx), %r10
    andq    %r10, %rcx
    incq    %r9
    testq   %rcx, %rcx
    jnz     .Lclear_bit

.Lstore_count:
    movq    %r9, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask0f:
    .fill   32, 1, 0x0f

.Lnibble_popcount:
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
