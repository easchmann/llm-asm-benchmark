        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        # rdi = n, rsi = a, rdx = counts
        cmpq    $4, %rdi
        jb      .Lscalar

        vmovdqa .Lnibble_lut(%rip), %ymm4
        vmovdqa .Lnibble_mask(%rip), %ymm5
        vpxor   %ymm6, %ymm6, %ymm6

        # Process four 64-bit elements per iteration.  Each byte's two
        # nibbles are looked up independently, then vpsadbw sums the eight
        # byte counts belonging to each original 64-bit element.
.Lvector_loop:
        vmovdqu (%rsi), %ymm0

        vpand   %ymm5, %ymm0, %ymm1       # low nibbles
        vpsrlw  $4, %ymm0, %ymm2
        vpand   %ymm5, %ymm2, %ymm2       # high nibbles

        vpshufb %ymm1, %ymm4, %ymm1       # counts for low nibbles
        vpshufb %ymm2, %ymm4, %ymm2       # counts for high nibbles
        vpaddb  %ymm2, %ymm1, %ymm1
        vpsadbw %ymm6, %ymm1, %ymm0

        vmovdqu %ymm0, (%rdx)
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvector_loop

        testq   %rdi, %rdi
        jz      .Ldone

        # Scalar tail: repeatedly clear the lowest set bit.
.Lscalar:
        movq    (%rsi), %rax
        xorl    %ecx, %ecx
        testq   %rax, %rax
        je      .Lstore_count

.Lbit_loop:
        leaq    -1(%rax), %r8
        incq    %rcx
        andq    %r8, %rax
        jne     .Lbit_loop

.Lstore_count:
        movq    %rcx, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
.Lnibble_lut:
        .byte   0, 1, 1, 2, 1, 2, 2, 3
        .byte   1, 2, 2, 3, 2, 3, 3, 4
        .byte   0, 1, 1, 2, 1, 2, 2, 3
        .byte   1, 2, 2, 3, 2, 3, 3, 4

        .p2align 5
.Lnibble_mask:
        .fill   32, 1, 0x0f

        .section .note.GNU-stack,"",@progbits
