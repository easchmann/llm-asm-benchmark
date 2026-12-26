    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Arguments: n = %rdi, a = %rsi
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # Load 8 elements of longs (2 x YMM)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # vpermq selectors used repeatedly
    # We'll use ymm8 = [1,0,3,2] (which swaps 64-bit halves in each 128-bit lane? Let's be careful.)
    # Actually let's use generic sorting network with exact vpermq selectors.
    #
    # For vpermq with IMM, result lane i = source lane imm[2i+1:2i].
    # Lanes: 0 | 1 | 2 | 3 (each 64 bits)
    #
    # We'll implement an optimal sorting network for 8 elements:
    #   [0,1],[2,3],[4,5],[6,7]   (stage 1)
    #   [0,2],[1,3],[4,6],[5,7]   (stage 2)
    #   [1,2],[5,6],[0,4],[3,7]   (stage 3)
    #   [1,5],[2,6]               (stage 4)
    #   [1,4],[3,6]               (stage 5)
    #   [2,4],[3,5]               (stage 6)
    #   [3,4]                     (stage 7)
    #
    # We will use 'compare and min/max' via vpminsq/vpmaxsq and then place back.
    # Since elements can be negative, we use vpminsq / vpmaxsq (signed 64-bit).
    # Note: vpminsq and vpmaxsq require AVX-512? No! vpminsq/vpmaxsq are AVX512.
    # Wait: vpminsq is AVX512VL. Actually vpcmpgtq (signed compare) is AVX2? No, vpcmpgtq is AVX2.
    # vpcmpgtq is AVX2 (VCMPGTQ with imm not, but PCMPGTQ ymm, ymm, ymm is AVX2).
    # Yes vpcmpgtq ymm, ymm, ymm is AVX2.
    #
    # So implement min/max using vpcmpgtq + vpblendvb.
    #
    # Function: minmax(a, b) -> min = min(a,b), max = max(a,b)
    #   vpcmpgtq %b, %a  gives mask where a > b (i.e., a is larger) -> use to pick b as min
    #
    # Let's define macro CMP_SWAP(regA, regB):
    #   vpcmpgtq regB, regA, mask    ; mask = (A > B) ? all1 : all0 per lane
    #   ; min = blend(B, A, mask) -- if mask, pick B (since A>B); else pick A
    #   ; Actually if A > B we want min = B; so min = blend from B where mask set, else A
    #   ; vpblendvb takes mask in highest bit
    #   vpblendvb mask, B, A, min -> selects from B where mask high bit set, else from A. Wait:
    #   vpblendvb ymm(1), ymm(2), ymm(3), mask -> imm3 selects src2 where mask bit set? Let's fix.
    #
    # VPBLENDVB ymm1, ymm2/m256, ymm3, ymm4
    #   ymm1 = for each byte, if ymm4's highest bit set -> byte from ymm3 (src2), else byte from ymm2 (src latency).
    # Wait actually: Intel doc:
    #   VPBLENDVB ymm1, ymm2, ymm3, ymm4: ymm1[i] = ymm4 highbit ? ymm3[i] : ymm2[i].
    # Source: (V)BLENDVB xmm1, xmm2/m128, xmm3 - selects bytes from (xmm2 or xmm3) based on mask in xmm4.
    # Yes, high bit set -> take from the 'last' register (ymm3 here).
    #
    # We'll instead use vpcmpgtq + vblendvpd maybe easier: vblendvpd is AVX (VBLENDVPD ymm1, ymm2, ymm3, ymm4)
    #   ymm1[i] = ymm4[i] high bit ? ymm3[i] : ymm2[i]. Yes for vblendvpd (AVX).
    # Actually VBLENDVPD: ymm1[i] = ymm4[i] higher (bit 63) ? ymm3[i] : ymm2[i]. Good.
    # We use vblendvpd (since 64-bit doubles lanes, but no need for FP) — but it's fine for integer data.
    # Actually VBLENDVPD is AVX1 integer-safe bit-blend. Good.

    # State: a0..a7 = lanes of ymm0 (=a0..a3) and ymm1 (=a4..a7)
    #
    # We'll track elements as:
    #   Nelem 0..3 = ymm0 lanes 0..3
    #   Nelem 4..7 = ymm1 lanes 0..3
    #
    # We'll define macro to implement compare-exchange on two elements within ymm0/ymm1 lanes using vpcmpgtq,
    # vblendvpd, vpermq plugging select masks. However all 8 elements are split in 2 ymm registers, and
    # compare-exchange between lanes in the same register is easy; cross-register needs vextracti128/insert.
    #
    # Simplify: use general approach where each stored element is loaded into a separate ymm (broadcasted)?
    # That would need 8 ymm. Too many. Instead we permute within ymm0 / ymm1.
    #
    # Actually simpler: since all comparisons are within each group of 8 in memory, and elements are laid out,
    # we could do the whole sort 'in registers' but using multiple ymm regs where each ymm holds 4 elements,
    # and operations are defined using vperm2i128 or vpermq for swaps.
    #
    # Alternative approach: load 8 elements broadcasted? We have registers ymm0..ymm15; we could hold the
    # 8 elements each in their own YMM register (broadcast from memory) and do compares. But then writing
    # back requires vextract to memory, doable with movq from xmm.
    #
    # But that uses ymm regs as long masks which is fine with integer data. Actually vpminsq needs AVX512.
    # So we'll use vpcmpgtq + vblendvpd. We can define each element as a ymm with 4 identical lanes (broadcasted).
    # Loading requires vpbroadcastq (AVX2). Then each ymm register represents exactly one element's value
    # replicated across 4 lanes. To write back, we can do vmovq from the ymm's low lane to memory.
    # This is not efficient but works and is simple.
    #
    # Strategy: Load 8 elements each broadcasted to ymm0..ymm7 (using vpbroadcastq from memory.
    # Then run sorting network comparing elements pairwise. The compare is lane-wise replicated; need only lane 0
    # - but all lanes have same values so works.
    # Then write each back as single quadword via vmovq from xmmN to memory.
    #
    # Register assignment:
    #   %ymm0 = e0, %ymm1 = e1, %ymm2 = e2, %ymm3 = e3
    #   %ymm4 = e4, %ymm5 = e5, %ymm6 = e6, %ymm7 = e7
    #
    # Comparisons: compare and swap two elements stored in YMM registers.
    #   CMPXCHG(%regA, %regB) macro:
    #     vpcmpgtq %regB, %regA, %ymm14    ; mask = A > B (set where A is bigger)
    #     vblendvpd %ymm14, %regB, %regA, %ymm15   ; Y15 = (A>B) ? B : A  -> min
    #     vblendvpd %ymm14, %regA, %regB, %ymm13   ; Y13 = (A>B) ? A : B  -> max
    #     vmovdqa %ymm15, %regA
    #     vmovdqa %ymm13, %regB
    #
    # Saves storming: use %ymm14 and %ymm15 (or one more). We can use %ymm10, %ymm11.
    #
    # However, careful: vblendvpd is AVX; AVX variant is "VBLENDVPD ymm1, ymm2, ymm3, ymm4" with the mask
    # as last operand. In AT&T syntax: vblendvpd %ymm4, %ymm3, %ymm2, %ymm1  (source ordering reversed).
    # AT&T syntax for VBLENDVPD ymm1, ymm2, ymm3, ymm4 is: vblendvpd %ymm4,%ymm3,%ymm2,%ymm1.
    #
    # In Intel syntax: VBLENDVPD ymm1, ymm2, ymm3, ymm4:
    #   ymm1 = for each lane, if ymm4 highbit set then ymm3 else ymm2.
    # In AT&T that reverses: vblendvpd  %ymm4, %ymm3, %ymm2, %ymm1  gives same as above.
    #
    # Wait — Actually in AT&T, the operand order for these 4-register instructions is often written as
    #   vblendvpd %ymm4, %ymm3, %ymm2, %ymm1 (dst last).
    # Yes so mask=%ymm4 (last in Intel), %ymm3 = src2 close to dst (Intel's ymm3), %ymm2 = as per Intel ymm2 list.
    # BUT order of %ymm3 and %ymm2 actually in AT&T follows same (dst, src2, src1, mask) reversed -> (mask, src1, src2, dst)? Hmm.
    #
    # Safest: use alternative instructions that don't have weird ordering: use vpcmpgtq to generate mask,
    # then vpor/vpand/vpxor to compute min and max:
    #   min = A ^ ((A ^ B) & maskchoose)
    # But 256-bit variants: use vpblendvb with mask generated high bits.
    # However, plenty simpler: generate a fully-described correct implementation with careful stdasm syntax:
    #
    # Alternative use: we can use "vpblendvb %ymmMask, %ymmSrcNOTsel, %ymmSrcSel, %ymmDst" order:
    # vblendvps/pd? Actually ymm variant AVX: VPBLENDVB: ymm1, ymm2/m256, ymm3, ymm4 (mask)  (Intel).
    # AT&T: vpblendvb %ymm4, %ymm3, %ymm2, %ymm1 (dst)=ymm1, mask ymm4, then two sources.
    # Per AT&T convention  operands are written dest-last. Then for these (src1=y4 mask?), order becomes:
    #   vpblendvb %ymmMask, %ymmSource_SelectedIfMask, %ymmSource_Other, %ymmDest
    # Given Intel: dst = highbit of ymm4 ? ymm3 : ymm2
    # AT&T: writes "vpblendvb %ymm4, %ymm3, %ymm2, %ymm1"
    # i.e. AT&T operand sequence: (mask=y4, src2=y3, src1=y2, dst=y1)
    # OK.
    #
    # Let me write the macro with correct syntax as I noted:
    # vblendvpd: Intel: dst = ymm4 highbit ? ymm3 : ymm2, AT&T: vblendvpd %ymm4, %ymm3, %ymm2, %ymm1

    # Now for minmax with A (regA), B (regB):
    #   mask = (A > B) ? 1 : 0  (use vpcmpgtq on A vs B -> set where A>B)
    #   Min = mask_set ? B : A
    #   Max = mask_set ? A : B
    #   With vblendvpd semantics: dst = (mask highbit set) ? ymm3 : ymm2.
    #   For Min: ymm3 = B (selected when mask set), ymm2 = A
    #   -> vblendvpd %mask, %regB, %regA, %Min
    #   For Max: ymm3 = A (selected when mask set), ymm2 = B  # since if A > B, max = A
    #   -> vblendvpd %mask, %regA, %regB, %Max

    # Now, write the sorting network using this macro. We'll optimize for use of only vpermq where needed.

    # Actually, since I've elected to use separate broadcasts, complexity is manageable. Keep vmovdqa as needed.

    # Load, broadcast:
    vpbroadcastq  0(%rsi), %ymm0
    vpbroadcastq  8(%rsi), %ymm1
    vpbroadcastq 16(%rsi), %ymm2
    vpbroadcastq 24(%rsi), %ymm3
    vpbroadcastq 32(%rsi), %ymm4
    vpbroadcastq 40(%rsi), %ymm5
    vpbroadcastq 48(%rsi), %ymm6
    vpbroadcastq 56(%rsi), %ymm7

    # ---------------- Sorting network for 8 elements ----------------
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    # macro CMPXCHG(A, B, TmpMask, Tmp1, Tmp2):
    vpcmpgtq  %ymm1, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm1, %ymm0, %ymm9     ; min
    vblendvpd %ymm8, %ymm0, %ymm1, %ymm10    ; max
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm1

    vpcmpgtq  %ymm3, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm3, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm3

    vpcmpgtq  %ymm5, %ymm4, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm4, %ymm9
    vblendvpd %ymm8, %ymm4, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm4
    vmovdqa   %ymm10, %ymm5

    vpcmpgtq  %ymm7, %ymm6, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm6, %ymm9
    vblendvpd %ymm8, %ymm6, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm6
    vmovdqa   %ymm10, %ymm7

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    vpcmpgtq  %ymm2, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm2, %ymm0, %ymm9
    vblendvpd %ymm8, %ymm0, %ymm2, %ymm10
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm2

    vpcmpgtq  %ymm3, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm3, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm3, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm3

    vpcmpgtq  %ymm6, %ymm4, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm4, %ymm9
    vblendvpd %ymm8, %ymm4, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm4
    vmovdqa   %ymm10, %ymm6

    vpcmpgtq  %ymm7, %ymm5, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm5, %ymm9
    vblendvpd %ymm8, %ymm5, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm5
    vmovdqa   %ymm10, %ymm7

    # Stage 3: (1,2), (5,6), (0,4), (3,7)
    vpcmpgtq  %ymm2, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm2, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm2, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm2

    vpcmpgtq  %ymm6, %ymm5, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm5, %ymm9
    vblendvpd %ymm8, %ymm5, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm5
    vmovdqa   %ymm10, %ymm6

    vpcmpgtq  %ymm4, %ymm0, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm0, %ymm9
    vblendvpd %ymm8, %ymm0, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm0
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm7, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm7, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm7, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm7

    # Stage 4: (1,5), (2,6), (0,4) done, (3,7) done already;
    # Original network: stage 4 is (1,5),(2,6); stage 5: (1,4),(3,6); stage 6: (2,4),(3,5); stage 7: (3,4).
    # Making sure it fully sorts.
    # But we swapped (0,4) and (3,7) in stage 3 above; original had those in stage 3 too. Good.

    vpcmpgtq  %ymm5, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm5

    vpcmpgtq  %ymm6, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm6

    # Stage 5: (1,4),(3,6)
    vpcmpgtq  %ymm4, %ymm1, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm1, %ymm9
    vblendvpd %ymm8, %ymm1, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm1
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm6, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm6, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm6, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm6

    # Stage 6: (2,4),(3,5)
    vpcmpgtq  %ymm4, %ymm2, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm2, %ymm9
    vblendvpd %ymm8, %ymm2, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm2
    vmovdqa   %ymm10, %ymm4

    vpcmpgtq  %ymm5, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm5, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm5, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm5

    # Stage 7: (3,4)
    vpcmpgtq  %ymm4, %ymm3, %ymm8
    vblendvpd %ymm8, %ymm4, %ymm3, %ymm9
    vblendvpd %ymm8, %ymm3, %ymm4, %ymm10
    vmovdqa   %ymm9,  %ymm3
    vmovdqa   %ymm10, %ymm4

    # Store the sorted 8 elements
    vmovq   %xmm0,  0(%rsi)
    vmovq   %xmm1,  8(%rsi)
    vmovq   %xmm2, 16(%rsi)
    vmovq   %xmm3, 24(%rsi)
    vmovq   %xmm4, 32(%rsi)
    vmovq   %xmm5, 40(%rsi)
    vmovq   %xmm6, 48(%rsi)
    vmovq   %xmm7, 56(%rsi)

    # Advance and loop
    addq    $64, %rsi
    subq    $8, %rdi
    jg      .Lloop

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
