    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    movq    %rdi, %rcx
    andq    $-4, %rcx
    jz      .scalar_loop
    xorq    %rax, %rax
    vmovdqu .LC_zero(%rip), %ymm8
    vmovdqu .LC_mask(%rip), %ymm9
    vmovdqu .LC0(%rip), %ymm10
.main_loop:
    vmovdqu (%rsi, %rax, 8), %ymm0
    vpand   %ymm9, %ymm0, %ymm1        # low nibbles
    vpandn  %ymm9, %ymm0, %ymm2        # ~mask & data = high nibbles
    vpsrlq  $4, %ymm2, %ymm2           # shift high nibbles to low position
    vpshufb %ymm10, %ymm1, %ymm1       # LUT for low nibbles
    vpshufb %ymm10, %ymm2, %ymm2       # LUT for high nibbles
    vpaddb  %ymm1, %ymm2, %ymm3        # per-byte popcount
    vpsadbw %ymm3, %ymm8, %ymm4        # sum 8 bytes per 64-bit output
    vmovdqu %ymm4, (%rdx, %rax, 8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .main_loop
    cmpq    %rdi, %rax
    jge     .done
.scalar_loop:
    cmpq    %rdi, %rax
    jge     .done
    movq    (%rsi, %rax, 8), %r8
    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8
    movq    %r8, %r9
    andq    %r10, %r9
    shrq    $1, %r8
    andq    %r10, %r8
    addq    %r9, %r8
    movq    %r8, %r9
    shrq    $2, %r9
    addq    %r9, %r8
    movabsq $0x3333333333333333, %r10
    andq    %r10, %r8
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    andq    %r10, %r8
    movq    %r8, %r9
    shrq    $8, %r9
    addq    %r9, %r8
    movabsq $0x00FF00FF00FF00FF, %r10
    andq    %r10, %r8
    movq    %r8, %r9
    shrq    $16, %r9
    addq    %r9, %r8
    movabsq $0x0000FFFF0000FFFF, %r10
    andq    %r10, %r8
    movq    %r8, %r9
    shrq    $32, %r9
    addq    %r9, %r8
    movq    %r8, (%rdx, %rax, 8)
    incq    %rax
    jmp     .scalar_loop
.done:
    vzeroupper
    ret

    .section .rodata
    .align 32
.LC_zero:
    .fill 32, 1, 0
.LC_mask:
    .fill 32, 1, 0x0F
.LC0:
    .byte 0, 1, 1, 2
    .byte 1, 2, 2, 3
    .byte 1, 2, 2, 3
    .byte 2, 3, 3, 4
    .byte 0, 1, 1, 2
    .byte 1, 2, 2, 3
    .byte 1, 2, 2, 3
    .byte 2, 3, 3, 4
