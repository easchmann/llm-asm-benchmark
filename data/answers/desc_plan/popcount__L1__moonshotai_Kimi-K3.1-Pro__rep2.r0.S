    .section .rodata
    .p2align 4
.Lpopcount_table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3
    .byte 1, 2, 2, 3, 2, 3, 3, 4
.Lnibble_mask:
    .fill 16, 1, 0x0f

    .text
    .globl popcount
    .type popcount, @function
popcount:
    movq %rdi, %rcx
    cmpq $4, %rcx
    jl .Ltail_check

    vbroadcasti128 .Lpopcount_table(%rip), %ymm3
    vbroadcasti128 .Lnibble_mask(%rip), %ymm4
    vpxor %ymm5, %ymm5, %ymm5

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    /* Look up the population count of every low nibble. */
    vpand %ymm4, %ymm0, %ymm1
    vpshufb %ymm1, %ymm3, %ymm1

    /* Extract every high nibble and look up its population count. */
    vpsrlw $4, %ymm0, %ymm2
    vpand %ymm4, %ymm2, %ymm2
    vpshufb %ymm2, %ymm3, %ymm2

    /* Sum both nibble counts, then sum each group of eight bytes. */
    vpaddb %ymm2, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm2
    vmovdqu %ymm2, (%rdx)

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lvector_loop

.Ltail_check:
    testq %rcx, %rcx
    jz .Ldone

    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    movabsq $0x0101010101010101, %rdi

.Lscalar_loop:
    movq (%rsi), %rax

    /* Two-bit partial population counts. */
    movq %rax, %r8
    shrq $1, %r8
    andq %r9, %r8
    subq %r8, %rax

    /* Four-bit partial population counts. */
    movq %rax, %r8
    andq %r10, %rax
    shrq $2, %r8
    andq %r10, %r8
    addq %r8, %rax

    /* Per-byte counts, followed by their horizontal sum. */
    movq %rax, %r8
    shrq $4, %r8
    addq %r8, %rax
    andq %r11, %rax
    imulq %rdi, %rax
    shrq $56, %rax

    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
