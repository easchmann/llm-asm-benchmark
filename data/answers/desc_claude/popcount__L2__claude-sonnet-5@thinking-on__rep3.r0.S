.section .rodata
.align 32
nibble_mask:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
popcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.text
.globl popcount
.p2align 4
popcount:
    # rdi = n, rsi = a (const unsigned long *), rdx = counts (long *)
    movq    %rdi, %rax        # rax = n
    xorq    %rcx, %rcx        # rcx = i = 0

    cmpq    $4, %rax
    jl      .Lscalar

    vmovdqa nibble_mask(%rip), %ymm0
    vmovdqa popcnt_lut(%rip), %ymm1
    vpxor   %ymm8, %ymm8, %ymm8   # zero register

    movq    %rax, %r8
    andq    $-4, %r8          # r8 = largest multiple of 4 <= n

.Lvec_loop:
    cmpq    %r8, %rcx
    jge     .Lvec_done

    vmovdqu (%rsi,%rcx,8), %ymm2      # load 4 x unsigned long (32 bytes)

    vpand   %ymm0, %ymm2, %ymm3       # low nibble of each byte
    vpsrlw  $4, %ymm2, %ymm4
    vpand   %ymm0, %ymm4, %ymm4       # high nibble of each byte (correct per-byte
                                       # thanks to word-granularity shift + per-byte mask)

    vpshufb %ymm3, %ymm1, %ymm5       # lut[low nibble]  -> bit count 0..4 per byte
    vpshufb %ymm4, %ymm1, %ymm6       # lut[high nibble] -> bit count 0..4 per byte
    vpaddb  %ymm5, %ymm6, %ymm7       # byte-wise popcount, range 0..8

    # psadbw sums the 8 bytes of each 64-bit lane into the low word of that
    # lane (vs zero), giving exactly the popcount of each original 64-bit value.
    vpsadbw %ymm8, %ymm7, %ymm9

    vmovdqu %ymm9, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    vzeroupper

.Lscalar:
    cmpq    %rax, %rcx
    jge     .Ldone

    movq    (%rsi,%rcx,8), %r9

    movq    %r9, %r10
    shrq    $1, %r10
    movabsq $0x5555555555555555, %r11
    andq    %r11, %r10
    subq    %r10, %r9

    movabsq $0x3333333333333333, %r11
    movq    %r9, %r10
    shrq    $2, %r10
    andq    %r11, %r9
    andq    %r11, %r10
    addq    %r10, %r9

    movq    %r9, %r10
    shrq    $4, %r10
    addq    %r10, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    andq    %r11, %r9

    movabsq $0x0101010101010101, %r11
    imulq   %r11, %r9
    shrq    $56, %r9

    movq    %r9, (%rdx,%rcx,8)

    incq    %rcx
    jmp     .Lscalar

.Ldone:
    ret
