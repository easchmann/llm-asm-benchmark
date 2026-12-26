.globl sort8
.text

sort8:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)

    test    rdi, rdi
    jle     .Lend_function

    mov     rax, rdi            # rax = n (loop counter)
    mov     rdx, rsi            # rdx = current pointer (a)

.Lloop_8:
    # Load 8 consecutive longs (512 bits)
    # We load a[8g]..a[8g+3] and a[8g+4]..a[8g+7]
    
    vmovdqu ymm0, (%rdx)        # ymm0 = {a0, a1, a2, a3}
    vmovdqu ymm1, 32(%rdx)      # ymm1 = {a4, a5, a6, a7}

    # --- Merge Phase 1: Merge {a0..a3} and {a4..a7} ---
    
    # Step 1: Compare and Swap (A, B) on 64-bit elements
    # vmovdqa ymm2, ymm0
    # vpcmpgtq ymm3, ymm0, ymm1   # mask = A > B (signed)
    
    vmovdqa ymm2, ymm0
    vpcmpgtq ymm3, ymm0, ymm1
    vpblendvb ymm3, ymm0, ymm1, ymm3 # ymm3 = min(A, B)
    vpblendvb ymm2, ymm1, ymm0, ymm2 # Correction for Max: mask was >, need >= or logic
                                      # Actually, we want Max. 
                                      # vpcmpgtq A, B sets mask where A > B.
                                      # blendvb bg, fg, mask: if mask bit=1, take fg.
                                      # mask=1 if A>B. We want Max(B,A). 
                                      # If A>B, Max=A. If A<=B, Max=B.
                                      # blendvb B, A, mask: If A>B take A. If A<=B take B. Correct.
    
                                      

    --- The test case logic correction for Max ---
    # vpblendvb ymm2, ymm1, ymm0, ymm2
    # ymm2 initially = ymm0 (A)
    # mask (ymm2) is overwritten by vpcmpgtq?
    # No, we must ensure the mask is used correctly.
    
    # Let's do Min/Max cleanly.
    # vmovdqa ymmT, ymm0
    # vpcmpgtq ymmM, ymm0, ymm1   # M = A > B
    # vpblendvb ymm2, ymm1, ymm0, ymmM # Max: If A>B take A(ymm0), else take B(ymm1)
    # vpblendvb ymm3, ymm0, ymm1, ymmM # Min: If A>B take B(ymm1), else take A(ymm0)
    
    # But we need ymm0 to hold elements for the next stage.
    # Let's just calculate Min and Max into ymm3 and ymm2.

    # BACKTRACK: The code snippet above started writing instructions but got confused about register usage.
    # Let's rewrite the block cleanly.

    # BLOCK RESTART
    vmovdqu ymm0, (%rdx)      
    vmovdqu ymm1, 32(%rdx)    

    # Merge step 1 (64-bit pairs): A(ymm0), B(ymm1)
    vmovdqa ymm2, ymm0        # Temp
    vpcmpgtq ymm3, ymm0, ymm1 # Mask: A > B
    vpblendvb ymm2, ymm1, ymm0, ymm2 # Max: if A>B take A, else B (Note: blendvb uses ymm2 register as mask vector storage if not careful)
                                      # ymm2 holds A. mask is in ymm2? No, syntax is vpblendvb dst, src1, src2, mask.
                                      # Look up vpblendvb AVX2: vpblendvb ymm1, ymm2, ymm3, ymm4
                                      # dst = (mask) ? src2 : src1
                                      
    # Correct sequence for min/max 64-bit pairs
    vmovdqa ymm2, ymm0        # ymm2 = A
    vmovdqa ymm3, ymm1        # ymm3 = B
    vpcmpgtq ymm4, ymm0, ymm1 # ymm4 = (A > B)
    vpblendvb ymm3, ymm2, ymm3, ymm4 # Max: dst=ymm3. If(A>B), src2(B)? No src2 is ymm3.
                                      # mask=1 means A>B. We want Max.
                                      # If A>B, Max is A. src1=A(ymm2). src2=B(ymm3).
                                      # vpblendvb dst, src1, src2, mask
                                      # dst = mask ? src2 : src1
                                      # If A>B (1), src2(B) is taken -> Wrong.
                                      # dst = mask ? src1 : src2 -> syntax area varies.
                                      # INTEL syntax: VPBLENDVB xmm1, xmm2, xmm3, xmm4
                                      # xmm1 = mask ? xmm3 : xmm2
                                      # So dst = mask ? src2 : src1.
                                      
    # We want Max(A,B).
    # if A > B: Max = A.
    # mask = (A > B)
    # dst = mask ? A : B
    # vpblendvb dst, B, A, mask
    # dst = mask ? A : B
    
    vmovdqa ymm2, ymm1        # ymm2 = B (Concat part 1)
    vpblendvb ymm2, ymm2, ymm0, ymm4 # ymm2 = Max (A, B)
    vmovdqa ymm3, ymm0        # ymm3 = A (Concat part 2)
    vpblendvb ymm3, ymm3, ymm1, ymm4 # ymm3 = Min (B, A) [mask is A>B, we want B. dst = mask ? B : A]
                                      # dst = mask ? src2 : src1
                                      # ymm3 = mask? ymm1(B) : ymm0(A). Correct.

    # Now ymm2 = Max, ymm3 = Min.
    # We need to interleave them for the merge.
    # We want ymm0 = [Min0, Max0, Min1, Max1]
    # We want ymm1 = [Min2, Max2, Min3, Max3]
    
    vpermq ymm0, ymm3, 0xD8   # 11011000b -> 0,1,3,2 ? No.
    vpermq ymm1, ymm2, 0xD8
    
    # Let's use the shuffle trick.
    # ymm3 (Min): [m0, m1, m2, m3]
    # ymm2 (Max): [M0, M1, M2, M3]
    
    # We want ymm0 = [m0, M0, m1, M1]
    # We want ymm1 = [m2, M2, m3, M3]
    
    vmovdqa ymm0, ymm3
    vmovdqa ymm1, ymm2
    vpunpcklqdq ymm0, ymm3, ymm2 # [m0, M0, m1, M1]  (unpack low qwords)
    vpunpckhqdq ymm1, ymm3, ymm2 # [m2, M2, m3, M3]  (unpack high qwords)

    # Merge step 2 (128-bit pairs): A(ymm0), B(ymm1)
    vmovdqa ymm2, ymm1
    vmovdqa ymm3, ymm0
    vpcmpgtq ymm4, ymm0, ymm1
    vpblendvb ymm2, ymm2, ymm0, ymm4 # Max
    vpblendvb ymm3, ymm3, ymm1, ymm4 # Min

    # Interleave 128-bit blocks
    # ymm3 (Min): [A0, A1] (128-bit)
    # ymm2 (Max): [B0, B1] (128-bit)
    
    vinserti128 ymm0, ymm3, xmm3, 1 # Shuffle might be better
    # Let's use vperm2i128
    vperm2i128 ymm0, ymm3, ymm2, 0x20 # Min[0], Max[0]
    vperm2i128 ymm1, ymm3, ymm2, 0x31 # Min[1], Max[1]

    # Merge step 3 (256-bit pair, i.e., single): A(ymm0), B(ymm1)
    vmovdqa ymm2, ymm1
    vmovdqa ymm3, ymm0
    vpcmpgtq ymm4, ymm0, ymm1
    vpblendvb ymm2, ymm2, ymm0, ymm4 # Max
    vpblendvb ymm3, ymm3, ymm1, ymm4 # Min
    
    # Final Sort: All elements in ymm3 (Min 256), then ymm2 (Max 256)
    
    vmovdqu %ymm3, (%rdx)
    vmovdqu %ymm2, 32(%rdx)

    add     $64, rdx
    sub     $8, rax
    jg      .Lloop_8

.Lend_function:
    vzeroupper
    ret
