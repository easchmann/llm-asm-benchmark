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
    #   ymm12-ymm15 = temporaries for popcnt macro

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

    # ymm7 = high nibble popcnt LUT (same as low, duplicated)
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
    vpopcnt_ymm %ymm0, %ymm8,  %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vpopcnt_ymm %ymm1, %ymm9,  %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vpopcnt_ymm %ymm2, %ymm10, %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13
    vpopcnt_ymm %ymm3, %ymm11, %ymm4, %ymm5, %ymm6, %ymm7, %ymm12, %ymm13

    # Horizontal sum each YMM (four 64-bit lanes) -> low 64 bits of XMM
    vpopcnt_hsum_ymm %ymm8,  %xmm8
    vpopcnt_hsum_ymm %ymm9,  %xmm9
    vpopcnt_hsum_ymm %ymm10, %xmm10
    vpopcnt_hsum_ymm %ymm11, %xmm11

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
# Macro: vpopcnt_ymm src, dst, c1, c_mask, lut_lo, lut_hi, tmp1, tmp2
# Computes population count of each byte in src YMM,
# sums pairs of bytes to 16-bit, then 32-bit, then 64-bit lanes.
# Result in dst: four 64-bit lane sums (popcounts of 4 uint64_t).
# Uses tmp1, tmp2 as temporaries (can be same register).
.macro vpopcnt_ymm src dst c1 c_mask lut_lo lut_hi tmp1 tmp2
    vmovdqa   \src, \dst                # dst = src
    vpand     \c_mask, \dst, \dst       # low nibbles
    vpshufb   \lut_lo, \dst, \dst       # lookup popcnt low nibble

    vmovdqa   \src, \tmp1               # tmp1 = src
    vpsrlb    $4, \tmp1                 # shift high nibbles to low
    vpand     \c_mask, \tmp1, \tmp1     # mask high nibbles
    vpshufb   \lut_hi, \tmp1, \tmp1     # lookup popcnt high nibble

    vpaddb    \tmp1, \dst, \dst         # byte popcounts (0..8)

    # Sum bytes to 64-bit lanes: vpsadbw against zero (c1 = 0x01...)
    # but vpsadbw sums abs diff; with c1 = 0x01, it's not zero.
    # Correct approach: vpsadbw against zero register.
    # We'll use vpxor to create a zero vector in tmp2.
    vpxor     \tmp2, \tmp2, \tmp2       # tmp2 = 0
    vpsadbw   \tmp2, \dst, \dst         # sum bytes to 64-bit lanes
.endm

# Macro: vpopcnt_hsum_ymm src_ymm, dst_xmm
# Horizontal add of four 64-bit lanes in src_ymm -> low 64 bits of dst_xmm.
.macro vpopcnt_hsum_ymm src dst
    vextracti128 $1, \src, \dst         # dst = high 128 bits (lanes 2,3)
    vpaddq    \dst, \src, \src          # src low 128: lane0+=lane2, lane1+=lane3
    vpsrldq   $8, \src, \dst            # dst = lane1 (now at offset 8)
    vpaddq    \dst, \src, \src          # src low 64: lane0 += lane1
    vmovq     \src, \dst                # result in dst (xmm)
.endm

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
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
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
