    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    xorq    %rcx, %rcx
    cmpq    $4, %rdi
    jl      .Ltail_check

    /* Process four 64-bit elements per iteration. */
    vpxor   %ymm7, %ymm7, %ymm7
    vmovdqa .LC_nibble_mask(%rip), %ymm1
    vmovdqa .LC_popcnt4(%rip), %ymm2
    leaq    -3(%rdi), %r10

.Lvector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0

    /* Select low nibbles. */
    vpand   %ymm0, %ymm1, %ymm3

    /* Isolate high nibbles in each byte. */
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm0, %ymm1, %ymm0

    /* Look up popcounts of both nibbles and add byte-wise. */
    vpshufb %ymm3, %ymm2, %ymm3
    vpshufb %ymm0, %ymm2, %ymm0
    vpaddb  %ymm0, %ymm3, %ymm0

    /* Sum the eight byte-counts in every 64-bit lane. */
    vpsadbw %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r10, %rcx
    jl      .Lvector_loop

    vzeroupper

.Ltail_check:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* At most three elements remain. */
    movq    (%rsi,%rcx,8), %rax
    xorl    %r10d, %r10d
    testq   %rax, %rax
    jz      .Ltail_store

.Ltail_count:
    leaq    -1(%rax), %r11
    andq    %r11, %rax
    incq    %r10
    testq   %rax, %rax
    jne     .Ltail_count

.Ltail_store:
    movq    %r10, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Ltail_check

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.LC_nibble_mask:
    .fill   32, 1, 0x0f

.LC_popcnt4:
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3
    .byte   1, 2, 2, 3, 2, 3, 3, 4

    .section .note.GNU-stack,"",@progbits
