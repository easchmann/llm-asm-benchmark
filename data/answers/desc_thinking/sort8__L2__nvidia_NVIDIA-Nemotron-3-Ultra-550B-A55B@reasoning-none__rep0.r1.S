.section .text
.global sort8
.type sort8, @function
sort8:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Lend

    movq    %rsi, %r8          # r8 = a (base pointer)
    movq    %rdi, %rcx         # rcx = n (remaining count)
    shrq    $3, %rcx           # rcx = n / 8 (number of groups)

.Lgroup_loop:
    # Load 8 longs (64 bytes) into two YMM registers:
    #   ymm0 = a[0..3]   (low  256 bits)
    #   ymm1 = a[4..7]   (high 256 bits)
    vmovdqu (%r8), %ymm0
    vmovdqu 32(%r8), %ymm1

    # ------------------------------------------------------------
    # Sort 4 elements in ymm0 (indices 0..3) and ymm1 (indices 4..7)
    # Using sorting network with vpermpd (permute within 128-bit lanes)
    # ------------------------------------------------------------
    # sort4(ymm0)
    vmovdqa     %ymm0, %ymm2
    vpermpd     $0x4e, %ymm0, %ymm3        # swap 0<->1, 2<->3 within lanes
    vmaxpd      %ymm0, %ymm3, %ymm4        # max pairs
    vminpd      %ymm0, %ymm3, %ymm0        # min pairs
    vpermpd     $0xb1, %ymm0, %ymm3        # cross pairs (0<->2, 1<->3)
    vmaxpd      %ymm0, %ymm3, %ymm4
    vminpd      %ymm0, %ymm3, %ymm0
    vpermpd     $0x4e, %ymm0, %ymm3        # adjacent pairs
    vmaxpd      %ymm0, %ymm3, %ymm4
    vminpd      %ymm0, %ymm3, %ymm0        # ymm0 = sorted low4

    # sort4(ymm1)
    vmovdqa     %ymm1, %ymm2
    vpermpd     $0x4e, %ymm1, %ymm3
    vmaxpd      %ymm1, %ymm3, %ymm4
    vminpd      %ymm1, %ymm3, %ymm1
    vpermpd     $0xb1, %ymm1, %ymm3
    vmaxpd      %ymm1, %ymm3, %ymm4
    vminpd      %ymm1, %ymm3, %ymm1
    vpermpd     $0x4e, %ymm1, %ymm3
    vmaxpd      %ymm1, %ymm3, %ymm4
    vminpd      %ymm1, %ymm3, %ymm1        # ymm1 = sorted high4

    # ------------------------------------------------------------
    # Merge the two sorted halves (ymm0=low4, ymm1=high4) into one sorted 8-element array
    # Using Batcher's odd-even merge for 8 elements
    # ------------------------------------------------------------

    # Step 1: Compare/Exchange with stride 4 (compare low[i] with high[i])
    vmovdqa     %ymm0, %ymm2               # low
    vmovdqa     %ymm1, %ymm3               # high
    vmaxpd      %ymm2, %ymm3, %ymm4        # max(low,high)
    vminpd      %ymm2, %ymm3, %ymm0        # min -> ymm0
    vmovdqa     %ymm4, %ymm1               # max -> ymm1

    # Step 2: Compare/Exchange with stride 2
    # Need to compare elements at distance 2: indices (0,2), (1,3), (4,6), (5,7)
    # This crosses 128-bit lane boundaries. Use vperm2f128 to bring elements together.
    # For ymm0 (min4): swap high 128-bit lane with low 128-bit lane rotated by 2 elements?
    # Better: vperm2f128 with control 0x01 swaps the two 128-bit halves.
    # Then vpermpd $0x4e swaps within lanes (0<->1, 2<->3).
    # Sequence for stride-2 merge on 8 elements in two YMM registers:
    # We want to compare ymm0[i] with ymm0[i+2] and ymm1[i] with ymm1[i+2].
    # Since ymm0 has indices 0..3 and ymm1 has 4..7:
    # Compare 0 with 2, 1 with 3 (inside ymm0 low lane)
    # Compare 4 with 6, 5 with 7 (inside ymm1 low lane? No, ymm1 is separate register)
    # Actually ymm0 holds 0,1,2,3. ymm1 holds 4,5,6,7.
    # Stride 2 pairs: (0,2), (1,3), (4,6), (5,7).
    # (0,2) and (1,3) are within ymm0 (lane 0).
    # (4,6) and (5,7) are within ymm1 (lane 0).
    # So we can just use vpermpd $0x4e on each register separately.

    vpermpd     $0x4e, %ymm0, %ymm2        # ymm0 permuted for stride 2
    vpermpd     $0x4e, %ymm1, %ymm3        # ymm1 permuted for stride 2
    vmaxpd      %ymm2, %ymm3, %ymm4
    vminpd      %ymm2, %ymm3, %ymm0
    vmovdqa     %ymm4, %ymm1

    # Step 3: Compare/Exchange with stride 1 (adjacent)
    # Pairs: (0,1), (2,3), (4,5), (6,7)
    # All within 128-bit lanes of each register.
    vpermpd     $0xb1, %ymm0, %ymm2        # swap 0<->1, 2<->3 within lanes (adjacent pairs)
    vpermpd     $0xb1, %ymm1, %ymm3
    vmaxpd      %ymm2, %ymm3, %ymm4
    vminpd      %ymm2, %ymm3, %ymm0
    vmovdqa     %ymm4, %ymm1

    # Now ymm0 has global min 4 (indices 0,1,2,3), ymm1 has global max 4 (indices 4,5,6,7)
    # But ymm1 elements are in reverse order within each 128-bit lane due to the network.
    # The max values ended up in ymm1 but the sorting network for merge reverses order.
    # Specifically, after odd-even merge, the upper half is bit-reversed.
    # Need to reverse ymm1 completely: indices 4,5,6,7 -> 7,6,5,4.
    # Since ymm1 holds 4 elements in low 128-bit lane (indices 4,5,6,7 in positions 0,1,2,3):
    # Reverse the 4 elements in the low lane: vpermpd $0x1b (3,2,1,0).
    # High lane is garbage/unused, but reverse it too for cleanliness.
    vpermpd     $0x1b, %ymm1, %ymm1

    # Store results
    vmovdqu %ymm0, (%r8)
    vmovdqu %ymm1, 32(%r8)

    addq    $64, %r8
    decq    %rcx
    jne     .Lgroup_loop

.Lend:
    vzeroupper
    ret
    .cfi_endproc
.size sort8, .-sort8
