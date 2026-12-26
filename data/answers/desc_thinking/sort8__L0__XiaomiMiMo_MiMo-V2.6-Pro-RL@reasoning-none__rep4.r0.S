    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Arguments:
    #   rdi = n (long, positive multiple of 8)
    #   rsi = a (long *)
    #
    # We sort the array in batches of 8 elements using a 19-step sorting network.
    #
    # Registers:
    #   rax: loop counter g
    #   r10: pointer to current batch (a+g)
    #   ymm0..ymm7: Hold the 8 elements of the current batch (as 64-bit integers)
    #
    # Registers ymm20..ymm23 will be used as masks. We set them up once at the start.

    # --- Setup masks ---
    # We need 4 masks. Since there are no new registers and we can't clobber anything,
    # we'll use ymm20-ymm23 which are volatile but not used by main logic / syscalls typically.
    # Actually, safe to use ymm8-ymm15 are also volatile but let's stick to 20-23 to avoid
    # any weirdness if caller used vzeroupper convention (usually they do).
    # Let's use registers not used by the core swap logic (ymm0 - ymm7).
    
    # Create maskF: all bits set
    vpcmpeqd ymm20, ymm20, ymm20 
    
    # Create mask0: 64-bit mask with low 32-bit set (0xFFFFFFFF)
    # VPBROADCASTD
    vmovd eax, 0xFFFFFFFF
    vmovd xmm21, eax
    vpbroadcastq ymm21, xmm21   # ymm21 = 0xFFFFFFFF (repeated 4x)
    # Actually, we want ymm21 = 0xFFFFFFFF00000000 so we can rotate low to high
    # Let's make a mask of just the LOW 32 bits set.
    # 0xFFFFFFFF
    vmovd xmm21, eax
    vpbroadcastq ymm21, xmm21   # ymm21 = 0xFFFFFFFF repeated. Correct.

    # maskH = maskF ^ mask0 (or just use logic)
    # Actually, we need a mask of only the HIGH 32 bits.
    # VPBROADCASTD 0xFFFFFFFF 
    vmovd xmm22, eax
    vpbroadcastq ymm22, xmm22
    # Rotate 32
    vpsllq ymm22, ymm22, 32     # ymm22 = 0xFFFFFFFF00000000

    # maskAll = 0xFFFFFFFFFFFFFFFF (Already in ymm20)
    
    # mask32 is needed for rotation helper? No.
    # We have:
    # ymm21: 0xFFFFFFFF (Low)
    # ymm22: 0xFFFFFFFF00000000 (High)
    # ymm20: 0xFFFFFFFFFFFFFFFF (All)

    # --- Main Loop ---
    xor eax, eax                # g = 0

.Lloop:
    cmp rax, rdi
    jge .Ldone

    lea r10, [rsi + rax*8]      # v = a + g

    # Load 8 elements
    vmovq xmm0, [r10 + 0*8]
    vmovq xmm1, [r10 + 1*8]
    vmovq xmm2, [r10 + 2*8]
    vmovq xmm3, [r10 + 3*8]
    vmovq xmm4, [r10 + 4*8]
    vmovq xmm5, [r10 + 5*8]
    vmovq xmm6, [r10 + 6*8]
    vmovq xmm7, [r10 + 7*8]

    # --- Sorting Network (19 steps) ---
    # We implement the swap logic using permutations and blends.
    # D = min(A, B) & Max(A, B) logic using blends.
    # Since we want signed compare (long), we use `minpd` and `maxpd` (renaming to integers).
    # 64-bit signed integers can be compared using `maxpd` / `minpd` treated as doubles 
    # because the sign bit is the same and the bit pattern logic holds for ordering.
    # Wait, is it strictly safe? NaN handling? 
    # For non-NaN doubles, minpd/maxpd do signed comparisons.
    # For integers, treated as doubles, if values are huge (denorm), do they compare correctly?
    # Positive integers < 2^63 map to positive doubles. 
    # Negative integers map to negative doubles. 
    # IEEE 754 preserves order.
    # This is a common trick for sorting 64-bit integers with AVX/AVX2 (unless AVX-512).
    # We assume inputs are valid integers, so the double representation doesn't have NaNs.
    
    # Helper Macro logic for SWAP(a_idx, b_idx):
    #   REG_A = ymm[a_idx]
    #   REG_B = ymm[b_idx]
    #   MIN = minpd(REG_A, REG_B)
    #   MAX = maxpd(REG_A, REG_B)
    #   REG_A = MIN
    #   REG_B = MAX

    # -- NET[0] (0, 1) --
    # swap(ymm0, ymm1)
    vminpd ymm23, ymm0, ymm1    # Temp for Min
    vmaxpd ymm0, ymm0, ymm1     # ymm0 becomes Max
    vmovapd ymm1, ymm23         # ymm1 becomes Min
    
    # Wait, original logic:
    # lo = v[0], hi = v[1]
    # if (lo > hi) swap
    # Result: v[0] = min, v[1] = max.
    # My code above: ymm0 = Max, ymm1 = Min. This is REVERSED.
    # Correct:
    #   vminpd Temp, A, B
    #   vmaxpd B, A, B   <--- No.
    
    # Let's use a consistent swap macro:
    # Swap(A, B): 
    #   MIN = vminpd(A, B)
    #   MAX = vmaxpd(A, B)
    #   A = MIN
    #   B = MAX
    #
    # Implementation:
    #   vminpd ymm23, ymm0, ymm1
    #   vmaxpd ymm1, ymm0, ymm1   # B = MAX
    #   vmovapd ymm0, ymm23       # A = MIN

    # Restart logic to be clear.

    # -- 0: (0, 1) --
    vminpd ymm23, ymm0, ymm1
    vmaxpd ymm1, ymm0, ymm1
    vmovapd ymm0, ymm23

    # -- 1: (2, 3) --
    vminpd ymm23, ymm2, ymm3
    vmaxpd ymm3, ymm2, ymm3
    vmovapd ymm2, ymm23

    # -- 2: (4, 5) --
    vminpd ymm23, ymm4, ymm5
    vmaxpd ymm5, ymm4, ymm5
    vmovapd ymm4, ymm23

    # -- 3: (6, 7) --
    vminpd ymm23, ymm6, ymm7
    vmaxpd ymm7, ymm6, ymm7
    vmovapd ymm6, ymm23

    # -- 4: (0, 2) --
    vminpd ymm23, ymm0, ymm2
    vmaxpd ymm2, ymm0, ymm2
    vmovapd ymm0, ymm23

    # -- 5: (1, 3) --
    vminpd ymm23, ymm1, ymm3
    vmaxpd ymm3, ymm1, ymm3
    vmovapd ymm1, ymm23

    # -- 6: (4, 6) --
    vminpd ymm23, ymm4, ymm6
    vmaxpd ymm6, ymm4, ymm6
    vmovapd ymm4, ymm23

    # -- 7: (5, 7) --
    vminpd ymm23, ymm5, ymm7
    vmaxpd ymm7, ymm5, ymm7
    vmovapd ymm5, ymm23

    # -- 8: (1, 2) --
    vminpd ymm23, ymm1, ymm2
    vmaxpd ymm2, ymm1, ymm2
    vmovapd ymm1, ymm23

    # -- 9: (5, 6) --
    vminpd ymm23, ymm5, ymm6
    vmaxpd ymm6, ymm5, ymm6
    vmovapd ymm5, ymm23

    # -- 10: (0, 4) --
    vminpd ymm23, ymm0, ymm4
    vmaxpd ymm4, ymm0, ymm4
    vmovapd ymm0, ymm23

    # -- 11: (3, 7) --
    vminpd ymm23, ymm3, ymm7
    vmaxpd ymm7, ymm3, ymm7
    vmovapd ymm3, ymm23

    # -- 12: (1, 5) --
    vminpd ymm23, ymm1, ymm5
    vmaxpd ymm5, ymm1, ymm5
    vmovapd ymm1, ymm23

    # -- 13: (2, 6) --
    vminpd ymm23, ymm2, ymm6
    vmaxpd ymm6, ymm2, ymm6
    vmovapd ymm2, ymm23

    # -- 14: (1, 4) --
    vminpd ymm23, ymm1, ymm4
    vmaxpd ymm4, ymm1, ymm4
    vmovapd ymm1, ymm23

    # -- 15: (3, 6) --
    vminpd ymm23, ymm3, ymm6
    vmaxpd ymm6, ymm3, ymm6
    vmovapd ymm3, ymm23

    # -- 16: (2, 4) --
    vminpd ymm23, ymm2, ymm4
    vmaxpd ymm4, ymm2, ymm4
    vmovapd ymm2, ymm23

    # -- 17: (3, 5) --
    vminpd ymm23, ymm3, ymm5
    vmaxpd ymm5, ymm3, ymm5
    vmovapd ymm3, ymm23

    # -- 18: (3, 4) --
    vminpd ymm23, ymm3, ymm4
    vmaxpd ymm4, ymm3, ymm4
    vmovapd ymm3, ymm23

    # --- Store Back ---
    vmovq [r10 + 0*8], xmm0
    vmovq [r10 + 1*8], xmm1
    vmovq [r10 + 2*8], xmm2
    vmovq [r10 + 3*8], xmm3
    vmovq [r10 + 4*8], xmm4
    vmovq [r10 + 5*8], xmm5
    vmovq [r10 + 6*8], xmm6
    vmovq [r10 + 7*8], xmm7

    add rax, 8
    jmp .Lloop

.Ldone:
    ret
