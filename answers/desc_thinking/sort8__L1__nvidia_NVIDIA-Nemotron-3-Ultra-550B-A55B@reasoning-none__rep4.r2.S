.section .text
.globl sort8
.type sort8, @function
sort8:
    # n in %rdi, a in %rsi
    testq %rdi, %rdi
    je .Lend

    vzeroupper
    movq %rdi, %rcx
    shrq $3, %rcx              # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    je .Lend

.Lgroup_loop:
    # Load 8 elements (64 bytes) into two YMM registers (4 elements each)
    # ymm0 = a[0..3], ymm1 = a[4..7]
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # ============================================================
    # Batcher's Odd-Even Merge Sort Network for 8 elements
    # Mapping: ymm0[0..3] = indices 0..3, ymm1[0..3] = indices 4..7
    # ============================================================

    # --- Stage 1: Sort adjacent pairs (0,1)(2,3) and (4,5)(6,7) ---
    # vpermq $0x4E swaps 0<->1 and 2<->3 within each 128-bit lane
    vpermq $0x4E, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0        # 0x55 = 0b01010101

    vpermq $0x4E, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm1

    # --- Stage 2: Sort pairs of pairs (0,2)(1,3) and (4,6)(5,7) ---
    # vpermq $0xB1 swaps 0<->2 and 1<->3 within each 128-bit lane
    vpermq $0xB1, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm0        # 0x33 = 0b00110011

    vpermq $0xB1, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm1

    # --- Stage 3: (1,2), (5,6), (0,4), (3,7) ---
    # (1,2) in ymm0: permute 0,2,1,3 -> control 0xD8 (11 01 10 00)
    vpermq $0xD8, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x0C, %ymm4, %ymm3, %ymm0        # 0x0C = 0b00001100 (take max at idx1,2)

    # (5,6) in ymm1: same as (1,2) since 5,6 are indices 1,2 in ymm1
    vpermq $0xD8, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x0C, %ymm4, %ymm3, %ymm1

    # (0,4) cross-register: ymm0[0] with ymm1[0]
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x01, %ymm0, %ymm3, %ymm0        # ymm0[0] = min
    vblendpd $0x01, %ymm1, %ymm2, %ymm1        # ymm1[0] = max

    # (3,7) cross-register: ymm0[3] with ymm1[3]
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x08, %ymm0, %ymm3, %ymm0        # ymm0[3] = min
    vblendpd $0x08, %ymm1, %ymm2, %ymm1        # ymm1[3] = max

    # --- Stage 4: (1,5), (2,6) ---
    # (1,5): ymm0[1] with ymm1[1]
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x02, %ymm0, %ymm3, %ymm0        # ymm0[1] = min
    vblendpd $0x02, %ymm1, %ymm2, %ymm1        # ymm1[1] = max

    # (2,6): ymm0[2] with ymm1[2]
    vmaxpd %ymm1, %ymm0, %ymm2
    vminpd %ymm1, %ymm0, %ymm3
    vblendpd $0x04, %ymm0, %ymm3, %ymm0        # ymm0[2] = min
    vblendpd $0x04, %ymm1, %ymm2, %ymm1        # ymm1[2] = max

    # --- Stage 5: (1,3), (4,6), (2,4), (3,5) ---
    # (1,3) in ymm0: swap indices 1 and 3. Permute 0,3,2,1 -> control 0x6C (00 11 10 01)
    vpermq $0x6C, %ymm0, %ymm2
    vmaxpd %ymm2, %ymm0, %ymm3
    vminpd %ymm2, %ymm0, %ymm4
    vblendpd $0x08, %ymm4, %ymm3, %ymm0        # idx3 from max, others from min

    # (4,6) in ymm1: indices 4,6 are 0,2 in ymm1. Swap 0<->2. Permute 2,1,0,3 -> control 0xC6 (10 01 00 11)
    vpermq $0xC6, %ymm1, %ymm2
    vmaxpd %ymm2, %ymm1, %ymm3
    vminpd %ymm2, %ymm1, %ymm4
    vblendpd $0x04, %ymm4, %ymm3, %ymm1        # idx2 from max, others from min

    # (2,4) cross: ymm0[2] with ymm1[0]
    # Align using vperm2f128: ymm2 = [ymm0_high, ymm1_low] = [ymm0[2],ymm0[3], ymm1[0],ymm1[1]]
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2
    # Swap indices 0 and 2 in ymm2 (which are ymm0[2] and ymm1[0]). Permute 2,1,0,3 -> 0xC6
    vpermq $0xC6, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x04, %ymm5, %ymm4, %ymm2        # ymm2[0]=min, ymm2[2]=max
    # Merge back: ymm0_high = ymm2_low, ymm1_low = ymm2_high
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0      # ymm0 = [ymm0_low, ymm2_low]
    vperm2f128 $0x31, %ymm2, %ymm1, %ymm1      # ymm1 = [ymm2_high, ymm1_high]

    # (3,5) cross: ymm0[3] with ymm1[1]
    # Align: ymm2 = [ymm0_high, ymm1_low] = [ymm0[2],ymm0[3], ymm1[0],ymm1[1]]
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2
    # Swap indices 1 and 2 in ymm2 (ymm0[3] and ymm1[0]). Permute 0,2,1,3 -> 0xD6 (11 01 10 00)
    vpermq $0xD6, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x06, %ymm5, %ymm4, %ymm2        # ymm2[1]=min, ymm2[2]=max
    # Merge back
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0      # ymm0 = [ymm0_low, ymm2_low]
    vperm2f128 $0x31, %ymm2, %ymm1, %ymm1      # ymm1 = [ymm2_high, ymm1_high]

    # --- Stage 6: (2,3), (4,5) ---
    # (2,3) in ymm0: sort high 128-bit lane (indices 2,3)
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2      # ymm2 = [ymm0_high, ymm0_low]
    vpermq $0x4E, %ymm2, %ymm3                 # Swap 0<->1 in each lane (affects ymm0_high in low lane of ymm2)
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x55, %ymm5, %ymm4, %ymm2        # Low lane of ymm2 now sorted
    vperm2f128 $0x20, %ymm0, %ymm2, %ymm0      # ymm0 = [ymm0_low, ymm2_low] (restored high lane sorted)

    # (4,5) in ymm1: sort low 128-bit lane (indices 4,5)
    vperm2f128 $0x00, %ymm1, %ymm1, %ymm2      # ymm2 = [ymm1_low, ymm1_low]
    vpermq $0x4E, %ymm2, %ymm3
    vmaxpd %ymm3, %ymm2, %ymm4
    vminpd %ymm3, %ymm2, %ymm5
    vblendpd $0x55, %ymm5, %ymm4, %ymm2        # Low lane of ymm2 now sorted
    vperm2f128 $0x20, %ymm2, %ymm1, %ymm1      # ymm1 = [ymm2_low, ymm1_high]

    # Store sorted 8 elements back to memory
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq $64, %rsi
    decq %rcx
    jne .Lgroup_loop

.Lend:
    vzeroupper
    ret
.size sort8, .-sort8
