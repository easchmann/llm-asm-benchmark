.section .rodata
.align 32
perm_idx_12:
    .long 2, 3, 4, 5, 0, 0, 0, 0   # vpermd indices to bring lanes 1,2 to lanes 0,1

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

    # Load constant for vpermd (used in stages 3 and 6)
    vmovdqa perm_idx_12(%rip), %ymm10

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
    vpermd  %ymm10, %ymm0, %ymm2            # ymm2 = [a1, a2, ...]
    vpermd  %ymm10, %ymm1, %ymm3            # ymm3 = [a5, a6, ...]
    vpermq  $0xB1, %ymm2, %ymm4             # swap pair (a2, a1)
    vpermq  $0xB1, %ymm3, %ymm5             # swap pair (a6, a5)
    vpminsq %ymm4, %ymm2, %ymm6             # mins
    vpmaxsq %ymm4, %ymm2, %ymm7             # maxs
    vblendpd $0x5, %ymm7, %ymm6, %ymm2      # ymm2 = [m12, M12, m56, M56]

    # Scatter results back to ymm0[1], ymm0[2] and ymm1[1], ymm1[2]
    vextracti128 $0, %ymm2, %xmm2           # [m12, M12]
    vextracti128 $1, %ymm2, %xmm3           # [m56, M56]

    vextracti128 $0, %ymm0, %xmm4           # ymm0 low = [a0, a1]
    vextracti128 $1, %ymm0, %xmm5           # ymm0 high = [a2, a3]
    # xmm4[1] = m12 (xmm2[0]): vshufpd $0, src2=xmm2, src1=xmm4, dest=xmm4
    vshufpd $0x0, %xmm2, %xmm4, %xmm4       # [a0, m12]
    # xmm5[0] = M12 (xmm2[1]): vshufpd $3, src2=xmm5, src1=xmm2, dest=xmm5
    vshufpd $0x3, %xmm5, %xmm2, %xmm5       # [M12, a3]
    vinserti128 $0, %xmm4, %ymm0, %ymm0
    vinserti128 $1, %xmm5, %ymm0, %ymm0

    vextracti128 $0, %ymm1, %xmm4           # ymm1 low = [a4, a5]
    vextracti128 $1, %ymm1, %xmm5           # ymm1 high = [a6, a7]
    # xmm4[1] = m56 (xmm3[0])
    vshufpd $0x0, %xmm3, %xmm4, %xmm4       # [a4, m56]
    # xmm5[0] = M56 (xmm3[1])
    vshufpd $0x3, %xmm5, %xmm3, %xmm5       # [M56, a7]
    vinserti128 $0, %xmm4, %ymm1, %ymm1
    vinserti128 $1, %xmm5, %ymm1, %ymm1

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
    # (1,2) and (5,6)
    vpermd  %ymm10, %ymm0, %ymm2
    vpermd  %ymm10, %ymm1, %ymm3
    vpermq  $0xB1, %ymm2, %ymm4
    vpermq  $0xB1, %ymm3, %ymm5
    vpminsq %ymm4, %ymm2, %ymm6
    vpmaxsq %ymm4, %ymm2, %ymm7
    vblendpd $0x5, %ymm7, %ymm6, %ymm2      # ymm2 = [m12, M12, m56, M56]

    vextracti128 $0, %ymm2, %xmm2           # [m12, M12]
    vextracti128 $1, %ymm2, %xmm3           # [m56, M56]

    vextracti128 $0, %ymm0, %xmm4
    vextracti128 $1, %ymm0, %xmm5
    vshufpd $0x0, %xmm2, %xmm4, %xmm4       # low[1] = m12
    vshufpd $0x3, %xmm5, %xmm2, %xmm5       # high[0] = M12
    vinserti128 $0, %xmm4, %ymm0, %ymm0
    vinserti128 $1, %xmm5, %ymm0, %ymm0

    vextracti128 $0, %ymm1, %xmm4
    vextracti128 $1, %ymm1, %xmm5
    vshufpd $0x0, %xmm3, %xmm4, %xmm4       # low[1] = m56
    vshufpd $0x3, %xmm5, %xmm3, %xmm5       # high[0] = M56
    vinserti128 $0, %xmm4, %ymm1, %ymm1
    vinserti128 $1, %xmm5, %ymm1, %ymm1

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
