.globl sort8
.type sort8, @function
sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of long)

    test %rdi, %rdi
    jz .Lend

    mov %rdi, %rcx
    shr $3, %rcx          # rcx = n / 8
    mov %rsi, %rdx        # rdx = current group pointer

.Lgroup_loop:
    # Load 8 elements (64 bytes) into YMM register
    vmovdqu (%rdx), %ymm0

    # ==== Sorting Network for 8 elements (AVX2) ====
    # Stage 1: Compare-swap adjacent pairs (0-1, 2-3, 4-5, 6-7)
    vpermq   $0xB1, %ymm0, %ymm1       # swap adjacent within 128-bit lanes
    vminpd   %ymm1, %ymm0, %ymm2
    vmaxpd   %ymm1, %ymm0, %ymm3
    vblendpd $0xAA, %ymm3, %ymm2, %ymm0   # 0xAA = 10101010 per lane

    # Stage 2: Compare-swap (0-2, 1-3, 4-6, 5-7)
    vpermq   $0x4E, %ymm0, %ymm1       # rotate left by 2 within lanes
    vminpd   %ymm1, %ymm0, %ymm2
    vmaxpd   %ymm1, %ymm0, %ymm3
    vblendpd $0xCC, %ymm3, %ymm2, %ymm0   # 0xCC = 11001100 per lane

    # Stage 3: Compare-swap (1-2, 5-6)
    vpermq   $0xD4, %ymm0, %ymm1       # swap indices 1<->2 in each lane
    vminpd   %ymm1, %ymm0, %ymm2
    vmaxpd   %ymm1, %ymm0, %ymm3
    vblendpd $0x44, %ymm3, %ymm2, %ymm0   # 0x44 = 01000100 per lane

    # Now ymm0 contains two sorted 4-element sequences:
    # low 128-bit:  a0 <= a1 <= a2 <= a3
    # high 128-bit: a4 <= a5 <= a6 <= a7

    # Stage 4: Merge the two sorted halves (compare-swap 0-4, 1-5, 2-6, 3-7)
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1   # swap 128-bit halves
    vminpd     %ymm1, %ymm0, %ymm2
    vmaxpd     %ymm1, %ymm0, %ymm3
    vperm2i128 $0x20, %ymm3, %ymm2, %ymm0   # low = mins, high = maxes

    # Stage 5: Compare-swap (2-4) and (3-5)
    # Need to compare low[2] with high[0] and low[3] with high[1]
    vperm2i128 $0x11, %ymm0, %ymm0, %ymm1   # ymm1 = [high, high]
    vpermq     $0x4E, %ymm1, %ymm1          # rotate left by 2: low lane = [high2, high3, high0, high1]
    vminpd     %ymm1, %ymm0, %ymm2
    vmaxpd     %ymm1, %ymm0, %ymm3
    # Blend results: low[2],low[3] from ymm2; high[0],high[1] from ymm3[2],ymm3[3]
    vpermq     $0x4E, %ymm3, %ymm4          # ymm4 low = [max24, max35, ...]
    vperm2i128 $0x20, %ymm4, %ymm4, %ymm4   # ymm4 high = [max24, max35, ...]
    # Blend low lane (indices 2,3) and high lane (indices 0,1)
    vextracti128 $0, %ymm0, %xmm5
    vextracti128 $0, %ymm2, %xmm6
    vblendpd     $0x0C, %xmm6, %xmm5, %xmm5      # replace low[2],low[3]
    vextracti128 $1, %ymm0, %xmm7
    vextracti128 $1, %ymm4, %xmm8
    vblendpd     $0x03, %xmm8, %xmm7, %xmm7      # replace high[0],high[1]
    vinserti128  $0, %xmm5, %ymm0, %ymm0
    vinserti128  $1, %xmm7, %ymm0, %ymm0

    # Stage 6: Compare-swap (1-2), (3-4), (5-6)
    # (1-2) and (5-6) are within lanes; (3-4) crosses lanes.
    # First handle (1-2) and (5-6) with vpermq
    vpermq     $0xD4, %ymm0, %ymm1       # swap 1<->2 in each lane
    vminpd     %ymm1, %ymm0, %ymm2
    vmaxpd     %ymm1, %ymm0, %ymm3
    vblendpd   $0x44, %ymm3, %ymm2, %ymm0   # blend for (1-2) and (5-6)

    # Now handle (3-4): compare low[3] and high[0]
    vextracti128 $0, %ymm0, %xmm5   # low lane
    vextracti128 $1, %ymm0, %xmm6   # high lane
    # Compare xmm5[3] and xmm6[0]
    vpermq     $0x0E, %xmm6, %xmm7       # xmm7 = [xmm6[1], xmm6[2], xmm6[3], xmm6[0]] -> [high1, high2, high3, high0]
    # We want high0 at position 3 to compare with xmm5[3]
    vpermq     $0x39, %xmm7, %xmm7       # rotate right by 1: [high0, high1, high2, high3] -> actually let's just use vpsrldq/vpslldq?
    # Simpler: use vpermilpd or vshufpd to get high0 into qword 3.
    # vshufpd $0x0F, %xmm6, %xmm6, %xmm7 -> xmm7 = [high0, high0]? No.
    # Use vpermq on xmm: control for dest[3]=src[0], others arbitrary.
    # vpermq $0xE4, %xmm6, %xmm7  # dest0=src1, dest1=src2, dest2=src3, dest3=src0 -> [high1, high2, high3, high0]
    # Then we want to compare xmm5[3] with xmm7[3].
    vpermq     $0xE4, %xmm6, %xmm7       # xmm7[3] = high0
    vminpd     %xmm7, %xmm5, %xmm8
    vmaxpd     %xmm7, %xmm5, %xmm9
    # Blend: xmm5[3] = min, xmm6[0] = max
    vblendpd   $0x08, %xmm8, %xmm5, %xmm5   # replace xmm5[3] with min (bit 3)
    # For xmm6[0], we need max. xmm9[3] = max.
    # Move xmm9[3] to xmm6[0].
    vpermq     $0x39, %xmm9, %xmm9       # rotate right by 1: [max, ...] -> xmm9[0] = max
    vblendpd   $0x01, %xmm9, %xmm6, %xmm6   # replace xmm6[0] with max
    # Combine back
    vinserti128  $0, %xmm5, %ymm0, %ymm0
    vinserti128  $1, %xmm6, %ymm0, %ymm0

    # Store sorted 8 elements
    vmovdqu %ymm0, (%rdx)

    add $64, %rdx
    dec %rcx
    jnz .Lgroup_loop

.Lend:
    ret
.size sort8, .-sort8
