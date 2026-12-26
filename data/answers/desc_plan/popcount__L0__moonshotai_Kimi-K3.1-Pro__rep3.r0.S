    .section .rodata
    .p2align 5
.Lpopcount_nibble_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lpopcount_nibble_mask:
    .rept 32
    .byte 0x0f
    .endr

    .text
    .globl popcount
    .type popcount, @function
popcount:
    # RAX = n rounded down to a multiple of four; RCX = element index.
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx

    # Initialize vector constants only if the vector loop will execute.
    testq   %rax, %rax
    je      .Lpopcount_tail_test

    vpxor   %ymm6, %ymm6, %ymm6
    vmovdqa .Lpopcount_nibble_mask(%rip), %ymm4
    vmovdqa .Lpopcount_nibble_lut(%rip), %ymm5

    .p2align 4
.Lpopcount_vector_loop:
    vmovdqu (%rsi, %rcx, 8), %ymm0

    # Look up population counts for all low and high nibbles.
    vpand   %ymm4, %ymm0, %ymm1
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2
    vpshufb %ymm1, %ymm5, %ymm1
    vpshufb %ymm2, %ymm5, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm1

    # Sum each eight-byte group, producing four 64-bit counts.
    vpsadbw %ymm6, %ymm1, %ymm3
    vmovdqu %ymm3, (%rdx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lpopcount_vector_loop

.Lpopcount_tail_test:
    cmpq    %rdi, %rcx
    jge     .Lpopcount_done

    .p2align 4
.Lpopcount_scalar_loop:
    movq    (%rsi, %rcx, 8), %r8
    xorl    %r9d, %r9d
    testq   %r8, %r8
    je      .Lpopcount_store_count

.Lpopcount_clear_bits:
    leaq    -1(%r8), %r10
    andq    %r10, %r8
    incq    %r9
    testq   %r8, %r8
    jne     .Lpopcount_clear_bits

.Lpopcount_store_count:
    movq    %r9, (%rdx, %rcx, 8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lpopcount_scalar_loop

.Lpopcount_done:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
