    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    movq    %rdi, %rax
    andq    $-4, %rax              # RAX = vector_limit = n rounded down to multiple of 4
    xorl    %ecx, %ecx             # RCX = i = 0
    testq   %rax, %rax
    jz      .Ltail_check

    # Vector constants (loaded only when the vector loop will run)
    vmovdqa .Lnibble_counts(%rip), %ymm3   # per-byte nibble popcount table, lane-replicated
    vmovdqa .Llow_nibble_mask(%rip), %ymm4 # 0x0f in every byte
    vpxor   %ymm5, %ymm5, %ymm5            # zero

.Lvector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0           # load 4 source words
    vpand   %ymm4, %ymm0, %ymm1            # low nibbles (shuffle indices)
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2            # high nibbles (shuffle indices)
    vpshufb %ymm1, %ymm3, %ymm6            # popcount of each low nibble: LUT[ymm1]
    vpshufb %ymm2, %ymm3, %ymm7            # popcount of each high nibble: LUT[ymm2]
    vpaddb  %ymm7, %ymm6, %ymm8            # per-byte counts (0..8)
    vpsadbw %ymm5, %ymm8, %ymm8            # sum each 8-byte group into its 64-bit lane
    vmovdqu %ymm8, (%rdx,%rcx,8)           # store 4 counts
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

.Ltail_check:
    cmpq    %rdi, %rcx
    jae     .Ldone

    # Scalar SWAR constants
    movabsq $0x5555555555555555, %r10
    movabsq $0x3333333333333333, %r11
    movabsq $0x0f0f0f0f0f0f0f0f, %r8

.Ltail_loop:
    movq    (%rsi,%rcx,8), %rax
    movq    %rax, %r9
    shrq    $1, %r9
    andq    %r10, %r9
    subq    %r9, %rax              # counts in 2-bit fields
    movq    %rax, %r9
    shrq    $2, %r9
    andq    %r11, %r9
    andq    %r11, %rax
    addq    %r9, %rax              # counts in 4-bit fields
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    %r8, %rax              # counts in bytes
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %rax              # low 64 bits only; RDX is not clobbered
    shrq    $56, %rax              # sum of the 8 byte counts
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_counts:
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Llow_nibble_mask:
    .fill   32, 1, 0x0f
