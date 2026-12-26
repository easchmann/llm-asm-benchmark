.section .text
.globl sort8
.type sort8, @function
sort8:
    # Arguments: n in %rdi, a in %rsi
    # n is positive multiple of 8
    mov     %rdi, %rcx
    shr     $3, %rcx                # rcx = n / 8 (number of groups)
    test    %rcx, %rcx
    jz      .Lend

.Lloop:
    # Load 8 elements (64 bytes) into %ymm0 (elements 0-3) and %ymm1 (elements 4-7)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # ------------------------------------------------------------
    # Stage 1: (0,1), (2,3), (4,5), (6,7)  -- adjacent pairs
    # ------------------------------------------------------------
    vpermq  $0xB1, %ymm0, %ymm2             # swap pairs within 128-bit lanes
    vpminsq %ymm2, %ymm0, %ymm3             # mins
    vpmaxsq %ymm2, %ymm0, %ymm4             # maxs
    vblendpd $0x5, %ymm4, %ymm3, %ymm0      # blend: [min01, max01, min23, max23]

    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vblendpd $0x5, %ymm4, %ymm3, %ymm1

    # ------------------------------------------------------------
    # Stage 2: (0,2), (1,3), (4,6), (5,7)  -- distance 2 (cross 128-bit halves)
    # ------------------------------------------------------------
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2   # swap halves: [2,3,0,1]
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vperm2i128 $0x30, %ymm3, %ymm4, %ymm0   # low from mins, high from maxs

    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vperm2i128 $0x30, %ymm3, %ymm4, %ymm1

    # ------------------------------------------------------------
    # Stage 3: (1,2), (5,6)  -- cross 128-bit boundary within register
    # ------------------------------------------------------------
    # Process ymm0: elements 1 and 2
    vextracti128 $0, %ymm0, %xmm2           # low  = [a0, a1]
    vextracti128 $1, %ymm0, %xmm3           # high = [a2, a3]
    vshufpd $0x2, %xmm2, %xmm3, %xmm4       # [a1, a2]
    vshufpd $0x1, %xmm3, %xmm2, %xmm5       # [a2, a1]
    vpminsq %xmm5, %xmm4, %xmm6             # min
    vpmaxsq %xmm5, %xmm4, %xmm7             # max
    vblendpd $0x1, %xmm7, %xmm6, %xmm4      # [min12, max12]
    # Scatter back: a1 <- min12, a2 <- max12
    vshufpd $0x1, %xmm4, %xmm2, %xmm2       # [a0, min12]
    vshufpd $0x2, %xmm3, %xmm4, %xmm3       # [max12, a3]
    vinserti128 $0, %xmm2, %ymm0, %ymm0
    vinserti128 $1, %xmm3, %ymm0, %ymm0

    # Process ymm1: elements 5 and 6 (lanes 1 and 2 of ymm1)
    vextracti128 $0, %ymm1, %xmm2           # low  = [a4, a5]
    vextracti128 $1, %ymm1, %xmm3           # high = [a6, a7]
    vshufpd $0x2, %xmm2, %xmm3, %xmm4       # [a5, a6]
    vshufpd $0x1, %xmm3, %xmm2, %xmm5       # [a6, a5]
    vpminsq %xmm5, %xmm4, %xmm6
    vpmaxsq %xmm5, %xmm4, %xmm7
    vblendpd $0x1, %xmm7, %xmm6, %xmm4      # [min56, max56]
    vshufpd $0x1, %xmm4, %xmm2, %xmm2       # [a4, min56]
    vshufpd $0x2, %xmm3, %xmm4, %xmm3       # [max56, a7]
    vinserti128 $0, %xmm2, %ymm1, %ymm1
    vinserti128 $1, %xmm3, %ymm1, %ymm1

    # ------------------------------------------------------------
    # Stage 4: (0,4), (1,5), (2,6), (3,7)  -- cross registers, same lane
    # ------------------------------------------------------------
    vpminsq %ymm1, %ymm0, %ymm2             # mins -> ymm2
    vpmaxsq %ymm1, %ymm0, %ymm1             # maxs -> ymm1
    vmovdqa %ymm2, %ymm0                    # ymm0 = mins

    # ------------------------------------------------------------
    # Stage 5: (2,4), (3,5)  -- ymm0[2],ymm1[0] and ymm0[3],ymm1[1]
    # ------------------------------------------------------------
    vperm2i128 $0x20, %ymm0, %ymm1, %ymm2   # [ymm1.low, ymm0.high] = [4,5,2,3]
    vperm2i128 $0x01, %ymm2, %ymm2, %ymm3   # swap halves -> [2,3,4,5]
    vpminsq %ymm3, %ymm2, %ymm4             # mins
    vpmaxsq %ymm3, %ymm2, %ymm5             # maxs
    vperm2i128 $0x30, %ymm4, %ymm5, %ymm2   # [min24, min35, max24, max35]

    vextracti128 $0, %ymm2, %xmm2           # mins low
    vextracti128 $1, %ymm2, %xmm3           # maxs high
    vinserti128 $1, %xmm2, %ymm0, %ymm0     # ymm0 high = mins
    vinserti128 $0, %xmm3, %ymm1, %ymm1     # ymm1 low = maxs

    # ------------------------------------------------------------
    # Stage 6: (1,2), (3,4), (5,6)
    #   (1,2) in ymm0, (5,6) in ymm1 -- same as Stage 3
    #   (3,4) cross registers: ymm0[3] and ymm1[0]
    # ------------------------------------------------------------
    # (1,2) in ymm0
    vextracti128 $0, %ymm0, %xmm2           # low  = [y0, y1]
    vextracti128 $1, %ymm0, %xmm3           # high = [y2, y3]
    vshufpd $0x2, %xmm2, %xmm3, %xmm4       # [y1, y2]
    vshufpd $0x1, %xmm3, %xmm2, %xmm5       # [y2, y1]
    vpminsq %xmm5, %xmm4, %xmm6
    vpmaxsq %xmm5, %xmm4, %xmm7
    vblendpd $0x1, %xmm7, %xmm6, %xmm4      # [min12, max12]
    vshufpd $0x1, %xmm4, %xmm2, %xmm2       # [y0, min12]
    vshufpd $0x2, %xmm3, %xmm4, %xmm3       # [max12, y3]
    vinserti128 $0, %xmm2, %ymm0, %ymm0
    vinserti128 $1, %xmm3, %ymm0, %ymm0

    # (5,6) in ymm1
    vextracti128 $0, %ymm1, %xmm2           # low  = [y4, y5]
    vextracti128 $1, %ymm1, %xmm3           # high = [y6, y7]
    vshufpd $0x2, %xmm2, %xmm3, %xmm4       # [y5, y6]
    vshufpd $0x1, %xmm3, %xmm2, %xmm5       # [y6, y5]
    vpminsq %xmm5, %xmm4, %xmm6
    vpmaxsq %xmm5, %xmm4, %xmm7
    vblendpd $0x1, %xmm7, %xmm6, %xmm4      # [min56, max56]
    vshufpd $0x1, %xmm4, %xmm2, %xmm2       # [y4, min56]
    vshufpd $0x2, %xmm3, %xmm4, %xmm3       # [max56, y7]
    vinserti128 $0, %xmm2, %ymm1, %ymm1
    vinserti128 $1, %xmm3, %ymm1, %ymm1

    # (3,4): ymm0[3] (high128[1]) and ymm1[0] (low128[0])
    vextracti128 $1, %ymm0, %xmm2           # ymm0 high = [y2, y3]
    vextracti128 $0, %ymm1, %xmm3           # ymm1 low  = [y4, y5]
    vshufpd $0x1, %xmm2, %xmm3, %xmm4       # [y3, y4]
    vshufpd $0x2, %xmm3, %xmm2, %xmm5       # [y4, y3]
    vpminsq %xmm5, %xmm4, %xmm6             # min
    vpmaxsq %xmm5, %xmm4, %xmm7             # max
    vblendpd $0x1, %xmm7, %xmm6, %xmm4      # [min34, max34]
    # xmm2 = [y2, y3] -> [y2, min34] (xmm4[0])
    vshufpd $0x1, %xmm4, %xmm2, %xmm2       # [y2, min34]
    # xmm3 = [y4, y5] -> [max34, y5] (xmm4[1])
    vshufpd $0x3, %xmm3, %xmm4, %xmm3       # [max34, y5]
    vinserti128 $1, %xmm2, %ymm0, %ymm0
    vinserti128 $0, %xmm3, %ymm1, %ymm1

    # ------------------------------------------------------------
    # Store sorted group
    # ------------------------------------------------------------
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Lend:
    vzeroupper
    ret
.size sort8, .-sort8
