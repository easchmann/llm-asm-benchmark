.text
.globl popcount
.type popcount, @function
.align 16
popcount:
    # System V AMD64 ABI:
    #   rdi = n (long)
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)
    #
    # Register usage:
    #   rcx = remaining element count
    #   rax = byte offset / index
    #   ymm0-ymm3 = loaded data (4 vectors = 32 elements)
    #   ymm4 = broadcast 0x01 (for vpsadbw)
    #   ymm5 = 0x0F nibble mask
    #   ymm6 = low nibble lookup table (duplicated 16B -> 32B)
    #   ymm7 = high nibble lookup table (duplicated 16B -> 32B)
    #   ymm8-ymm11 = popcount results for 4 vectors
    #   ymm12-ymm13 = temporaries for popcnt macro

    mov     %rdi, %rcx                # rcx = n
    test    %rcx, %rcx
    jle     .Ldone                    # n <= 0 (spec says n>=1, but be safe)

    # --- constants in vector registers ---
    # ymm4 = 0x0101... (byte-wise 1s for vpsadbw)
    vpcmpeqb %ymm4, %ymm4, %ymm4      # all ones
    vpsubb   .Lc_neg1_256(%rip), %ymm4, %ymm4   # 0 - (-1) = 1

    # ymm5 = 0x0F0F... (nibble mask)
    vmovdqa  .Lc_0f_256(%rip), %ymm5

    # ymm6 = low nibble popcnt LUT (16 bytes duplicated to 32 bytes)
    vmovdqa  .Llut_lo(%rip), %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6

    # ymm7 = high nibble lookup table (same as low, duplicated)
    vmovdqa  .Llut_hi(%rip), %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7

    xor     %rax, %rax                # byte offset = 0

.Lvec_loop:
    cmp     $32, %rcx
    jl      .Lvec_done                # fewer than 32 elements left

    # Load 32 elements (4 YMM = 4*32 bytes = 128 bytes = 32 * 8 bytes)
    vmovdqu  (%rsi,%rax), %ymm0
    vmovdqu  32(%rsi,%rax), %ymm1
    vmovdqu  64(%rsi,%rax), %ymm2
    vmovdqu  96(%rsi,%rax), %ymm3

    # Popcount each YMM -> results in ymm8..ymm11
    # Macro uses: src, dst, c1, c_mask, lut_lo, lut_hi, tmp1, tmp2
    # vpopcnt_ymm %ymm0, %ymm8,  %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vmovdqa   %ymm0, %ymm8
    vpand     %ymm5, %ymm8, %ymm8
    vpshufb   %ymm6, %ymm8, %ymm8

    vmovdqa   %ymm0, %ymm12
    vpsrlq    $4, %ymm12, %ymm12
    vpand     %ymm5, %ymm12, %ymm12
    vpshufb   %ymm7, %ymm12, %ymm12

    vpaddb    %ymm12, %ymm8, %ymm8
    vpxor     %ymm13, %ymm13, %ymm13
    vpsadbw   %ymm13, %ymm8, %ymm8

    # vpopcnt_ymm %ymm1, %ymm9,  %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vmovdqa   %ymm1, %ymm9
    vpand     %ymm5, %ymm9, %ymm9
    vpshufb   %ymm6, %ymm9, %ymm9

    vmovdqa   %ymm1, %ymm12
    vpsrlq    $4, %ymm12, %ymm12
    vpand     %ymm5, %ymm12, %ymm12
    vpshufb   %ymm7, %ymm12, %ymm12

    vpaddb    %ymm12, %ymm9, %ymm9
    vpxor     %ymm13, %ymm13, %ymm13
    vpsadbw   %ymm13, %ymm9, %ymm9

    # vpopcnt_ymm %ymm2, %ymm10, %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vmovdqa   %ymm2, %ymm10
    vpand     %ymm5, %ymm10, %ymm10
    vpshufb   %ymm6, %ymm10, %ymm10

    vmovdqa   %ymm2, %ymm12
    vpsrlq    $4, %ymm12, %ymm12
    vpand     %ymm5, %ymm12, %ymm12
    vpshufb   %ymm7, %ymm12, %ymm12

    vpaddb    %ymm12, %ymm10, %ymm10
    vpxor     %ymm13, %ymm13, %ymm13
    vpsadbw   %ymm13, %ymm10, %ymm10

    # vpopcnt_ymm %ymm3, %ymm11, %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vmovdqa   %ymm3, %ymm11
    vpand     %ymm5, %ymm11, %ymm11
    vpshufb   %ymm6, %ymm11, %ymm11

    vmovdqa   %ymm3, %ymm12
    vpsrlq    $4, %ymm12, %ymm12
    vpand     %ymm5, %ymm12, %ymm12
    vpshufb   %ymm7, %ymm12, %ymm12

    vpaddb    %ymm12, %ymm11, %ymm11
    vpxor     %ymm13, %ymm13, %ymm13
    vpsadbw   %ymm13, %ymm11, %ymm11

    # Horizontal sum each YMM (four 64-bit lanes) -> low 64 bits of XMM
    # vpopcnt_hsum_ymm %ymm8,  %xmm8
    vextracti128 $1, %ymm8, %xmm9
    vpaddq    %xmm9, %xmm8, %xmm8
    vpsrldq   $8, %xmm8, %xmm9
    vpaddq    %xmm9, %xmm8, %xmm8

    # vpopcnt_hsum_ymm %ymm9,  %xmm9
    vextracti128 $1, %ymm9, %xmm10
    vpaddq    %xmm10, %xmm9, %xmm9
    vpsrldq   $8, %xmm9, %xmm10
    vpaddq    %xmm10, %xmm9, %xmm9

    # vpopcnt_hsum_ymm %ymm10, %xmm10
    vextracti128 $1, %ymm10, %xmm11
    vpaddq    %xmm11, %xmm10, %xmm10
    vpsrldq   $8, %xmm10, %xmm11
    vpaddq    %xmm11, %xmm10, %xmm10

    # vpopcnt_hsum_ymm %ymm11, %xmm11
    vextracti128 $1, %ymm11, %xmm12
    vpaddq    %xmm12, %xmm11, %xmm11
    vpsrldq   $8, %xmm11, %xmm12
    vpaddq    %xmm12, %xmm11, %xmm11

    # Store 4 results (8 bytes each)
    vmovq    %xmm8,  (%rdx,%rax)
    vmovq    %xmm9,  8(%rdx,%rax)
    vmovq    %xmm10, 16(%rdx,%rax)
    vmovq    %xmm11, 24(%rdx,%rax)

    add     $128, %rax              # advance by 128 bytes = 32 elements
    sub     $32, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar cleanup for remaining elements (rcx < 32)
    test    %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi,%rax), %r8
    popcnt  %r8, %r8
    mov     %r8, (%rdx,%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

# ------------------------------------------------------------
.section .rodata
.align 32
.Lc_neg1_256:
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF

.Lc_0f_256:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0xFF,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F

# Popcount lookup for low nibble (0..15)
.align 16
.Llut_lo:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

# Popcount lookup for high nibble (same values)
.align 16
.Llut_hi:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.size popcount, .-popcount

