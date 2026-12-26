#include <linux/unistd.h>

.section .rodata
    .align 32
LC_NET:
    /* 19 comparators, 32-bit indices to match 'int NET[19][2]' */
    .long 0, 1
    .long 2, 3
    .long 4, 5
    .long 6, 7
    .long 0, 2
    .long 1, 3
    .long 4, 6
    .long 5, 7
    .long 1, 2
    .long 5, 6
    .long 0, 4
    .long 3, 7
    .long 1, 5
    .long 2, 6
    .long 1, 4
    .long 3, 6
    .long 2, 4
    .long 3, 5
    .long 3, 4

.section .text
    .globl sort8
    .type sort8, @function
sort8:
    /* 
     * void sort8(long n, long *a)
     * RDI = n (count, multiple of 8)
     * RSI = a (pointer to array)
     */
    
    testq %rdi, %rdi
    jz .L_return

    xorl %rax, %rax         /* group index g = 0 */

.L_outer_loop:
    /* Load 8 elements (64 bytes) from a[g] into YMM0 */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* Execute the 19 compare-swap steps from NET */
    /* Step 0: {0, 1} */
    vpermq $0x44, %ymm0, %ymm1        /* swap lanes 0<->1, 4<->5 */
    vmaxpd %ymm0, %ymm1, %ymm2        /* max(orig, swapped) -> hi */
    vminpd %ymm0, %ymm1, %ymm0        /* min(orig, swapped) -> lo */
    vpermq $0x44, %ymm2, %ymm1        /* swap back hi lanes */
    vblendpd $0x55, %ymm0, %ymm1, %ymm0 /* merge: lo(even), hi(odd) */

    /* Step 1: {2, 3} */
    vpermq $0x11, %ymm0, %ymm1        /* swap lanes 2<->3, 6<->7 */
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x11, %ymm2, %ymm1
    vblendpd $0x33, %ymm0, %ymm1, %ymm0 /* mask 0x33: keep 0,1; swap 2,3; keep 4,5; swap 6,7 */

    /* Step 2: {4, 5} -> same as Step 0 (lanes 0,1 and 4,5 correspond to array idx 4,5) */
    vpermq $0x44, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x44, %ymm2, %ymm1
    vblendpd $0x55, %ymm0, %ymm1, %ymm0

    /* Step 3: {6, 7} -> same as Step 1 */
    vpermq $0x11, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x11, %ymm2, %ymm1
    vblendpd $0x33, %ymm0, %ymm1, %ymm0

    /* Step 4: {0, 2} */
    vpermq $0x88, %ymm0, %ymm1        /* swap 0<->2, 4<->6 */
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x88, %ymm2, %ymm1
    vblendpd $0x0f, %ymm0, %ymm1, %ymm0 /* mask 0x0F: swap 0,2; keep 1,3; swap 4,6; keep 5,7 */

    /* Step 5: {1, 3} */
    vpermq $0x22, %ymm0, %ymm1        /* swap 1<->3, 5<->7 */
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x22, %ymm2, %ymm1
    vblendpd $0xf0, %ymm0, %ymm1, %ymm0 /* mask 0xF0: keep 0,2; swap 1,3; keep 4,6; swap 5,7 */

    /* Step 6: {4, 6} -> same as Step 4 */
    vpermq $0x88, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x88, %ymm2, %ymm1
    vblendpd $0x0f, %ymm0, %ymm1, %ymm0

    /* Step 7: {5, 7} -> same as Step 5 */
    vpermq $0x22, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0x22, %ymm2, %ymm1
    vblendpd $0xf0, %ymm0, %ymm1, %ymm0

    /* Step 8: {1, 2} */
    vpermq $0x39, %ymm0, %ymm1        /* swap 1<->2, 5<->6 (D8=11 01 10 00 = 0xD8? Wait. 0<->1=44. 1<->2: 0,2,1,3 = 10011000=0x98? Let's calc: q3=3,q2=1,q1=2,q0=0 -> 11 01 10 00 = 0xD4. Check: src1->dst0, src2->dst1, src1->dst1? No. vpermq imm8: dst[i] = src[imm8[2i+1:2i]].
       We want: dst[0]=src[0], dst[1]=src[2], dst[2]=src[1], dst[3]=src[3].
       imm8[1:0]=0, imm8[3:2]=2, imm8[5:4]=1, imm8[7:6]=3 -> 11 01 10 00 = 0xD4. 
       Same for high 128: lanes 4,5,6,7 -> 4,6,5,7. Imm8 same. */
    vpermq $0xd4, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0xd4, %ymm2, %ymm1
    /* Blend mask: keep 0,3,4,7. Swap 1,2 and 5,6.
       Lane 0: keep (0), 1: swap (1), 2: swap (1), 3: keep (0), 4: keep (0), 5: swap (1), 6: swap (1), 7: keep (0).
       Mask bits (lane 7..0): 0 1 1 0 0 1 1 0 = 0x66 */
    vblendpd $0x66, %ymm0, %ymm1, %ymm0

    /* Step 9: {5, 6} -> same as Step 8 */
    vpermq $0xd4, %ymm0, %ymm1
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vpermq $0xd4, %ymm2, %ymm1
    vblendpd $0x66, %ymm0, %ymm1, %ymm0

    /* Step 10: {0, 4} (Cross 128-bit lanes) */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1 /* Swap high/low 128-bit */
    vmaxpd %ymm0, %ymm1, %ymm2
    vminpd %ymm0, %ymm1, %ymm0
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vblendpd $0x0f, %ymm0, %ymm1, %ymm0 /* Low 128 (lanes 0-3) take from lo (min), High 128 (lanes 4-7) take from hi (max swapped back).
                                            Wait: vperm2f128 $1 swaps halves.
                                            vminpd gives min in %ymm0 (lanes 0-3 = min(v0,v4), lanes 4-7 = min(v4,v0)? No.
                                            %ymm0 = [a0,a1,a2,a3, a4,a5,a6,a7]
                                            %ymm1 = [a4,a5,a6,a7, a0,a1,a2,a3]
                                            vminpd %ymm0, %ymm1 -> %ymm2 = [min(a0,a4), min(a1,a5), min(a2,a6), min(a3,a7), min(a4,a0), ...]
                                            vmaxpd -> %ymm0 = [max(a0,a4), ...]
                                            We want result: [min(a0,a4), a1, a2, a3, max(a0,a4), a5, a6, a7]
                                            So for lanes 0,4 we select min/max. Others keep original %ymm0 (which is a1,a2,a3,a5,a6,a7).
                                            But %ymm0 currently holds max. %ymm2 holds min.
                                            We need to blend %ymm2 (min) into lane 0, and %ymm0 (max) into lane 4.
                                            Original values for 1,2,3,5,6,7 are in... we overwrote %ymm0 with max.
                                            We need a copy of original. Or use 3 registers.
                                            Standard pattern:
                                            vperm2f128 $1, %ymm0, %ymm0, %ymm1  ; %ymm1 = swapped
                                            vminpd %ymm0, %ymm1, %ymm2          ; %ymm2 = min
                                            vmaxpd %ymm0, %ymm1, %ymm0          ; %ymm0 = max
                                            vperm2f128 $1, %ymm2, %ymm2, %ymm1  ; %ymm1 = min swapped back (lane 0=min(a4,a0), lane 4=min(a0,a4))
                                            vperm2f128 $1, %ymm0, %ymm0, %ymm3  ; %ymm3 = max swapped back
                                            ; Now blend: Lane 0 from %ymm1 (min), Lane 4 from %ymm3 (max), others from original?
                                            But we lost original in %ymm0.
                                            Better: Keep original in %ymm4?
                                            Or: vminpd/%ymm0, %ymm1, %ymm2. vmaxpd/%ymm0, %ymm1, %ymm3.
                                            Then blend %ymm2 and %ymm3 into %ymm0 using original lanes for others?
                                            We can't easily get original lanes 1,2,3,5,6,7 back unless saved.
                                            Actually, for {0,4}, only lanes 0 and 4 change.
                                            vminpd %ymm0, %ymm1, %ymm2 -> %ymm2 has correct min at 0,4.
                                            vmaxpd %ymm0, %ymm1, %ymm3 -> %ymm3 has correct max at 0,4.
                                            We want result: lane 0 = %ymm2[0], lane 4 = %ymm3[4], others = %ymm0[orig].
                                            But %ymm0 is overwritten by vmaxpd.
                                            So: 
                                            vmovdqa %ymm0, %ymm4   ; save original
                                            vperm2f128 $1, %ymm0, %ymm0, %ymm1
                                            vminpd %ymm0, %ymm1, %ymm2
                                            vmaxpd %ymm0, %ymm1, %ymm0
                                            vperm2f128 $1, %ymm2, %ymm2, %ymm1 ; min swapped
                                            vperm2f128 $1, %ymm0, %ymm0, %ymm3 ; max swapped
                                            ; Blend: Lane 0 from %ymm1, Lane 4 from %ymm3, Rest from %ymm4.
                                            vblendpd $0x11, %ymm4, %ymm1, %ymm0 ; Lane 0 from %ymm1 (min), Lane 4 from %ymm4? No.
                                            Mask 0x11 = 0001 0001. Bit 0=1 (take src2 lane 0), Bit 4=1 (take src2 lane 4).
                                            Src2 = %ymm1 (min swapped). Lane 0 of %ymm1 = min(a0,a4). Lane 4 of %ymm1 = min(a4,a0) = min(a0,a4).
                                            We need Lane 4 = max.
                                            This is getting complicated with 19 steps. Register pressure is high.
                                            Let's use the stack or spill slots? No, 16 YMM regs available.
                                            Let's stick to the pattern: Load/Store to stack for cross-lane? No.
                                            Let's just use the 3-reg swap pattern for in-lane, and for cross-lane use 4 regs.
                                            Regs: ymm0 (data), ymm1 (tmp swap), ymm2 (min), ymm3 (max), ymm4 (saved orig).
                                            This works. We have 16 regs. */

    /* 
     * Register allocation strategy:
     * %ymm0: Current working vector (updated in place mostly)
     * %ymm1: Permuted/Swapped vector
     * %ymm2: Min result
     * %ymm3: Max result
     * %ymm4: Saved original (for cross-lane blends where we need untouched lanes)
     * %ymm5-%ymm15: Free.
     * For in-lane swaps (0-9, 13-18), we can do 3-reg: ymm0, ymm1, ymm2.
     * For cross-lane (10, 11, 12), we need 4-5 regs.
     */

    /* Re-evaluating Step 10 {0,4} with 5 regs */
    /* %ymm0 = current data */
    vmovdqa %ymm0, %ymm4          /* Save original */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  /* %ymm1 = [a4..a7, a0..a3] */
    vminpd %ymm0, %ymm1, %ymm2    /* %ymm2 = min pairs */
    vmaxpd %ymm0, %ymm1, %ymm3    /* %ymm3 = max pairs */
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1  /* %ymm1 = min swapped back -> lane 0=min(a0,a4), lane 4=min(a0,a4) */
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm3  /* %ymm3 = max swapped back -> lane 0=max(a0,a4), lane 4=max(a0,a4) */
    /* Result: lane 0 = min (from %ymm1), lane 4 = max (from %ymm3), others = original (from %ymm4) */
    /* Blend: Lane 0 from %ymm1, Lane 4 from %ymm3. Mask for %ymm1: bit 0. Mask for %ymm3: bit 4. */
    /* vblendpd only takes two sources. 
       Blend 1: vblendpd $0x01, %ymm4, %ymm1, %ymm0 -> %ymm0 has lane 0 = min, others = orig.
       Blend 2: vblendpd $0x10, %ymm0, %ymm3, %ymm0 -> %ymm0 has lane 4 = max, others = prev (min/orig).
    */
    vblendpd $0x01, %ymm4, %ymm1, %ymm0
    vblendpd $0x10, %ymm0, %ymm3, %ymm0

    /* Step 11: {3, 7} (Cross lane: idx 3 in low, idx 7 in high -> lanes 3 and 7) */
    vmovdqa %ymm0, %ymm4
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vminpd %ymm0, %ymm1, %ymm2
    vmaxpd %ymm0, %ymm1, %ymm3
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm3
    /* Lane 3 (bit 3=0x08), Lane 7 (bit 7=0x80) */
    vblendpd $0x08, %ymm4, %ymm1, %ymm0
    vblendpd $0x80, %ymm0, %ymm3, %ymm0

    /* Step 12: {1, 5} (Cross lane: lanes 1 and 5) */
    vmovdqa %ymm0, %ymm4
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vminpd %ymm0, %ymm1, %ymm2
    vmaxpd %ymm0, %ymm1, %ymm3
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm3
    /* Lane 1 (0x02), Lane 5 (0x20) */
    vblendpd $0x02, %ymm4, %ymm1, %ymm0
    vblendpd $0x20, %ymm0, %ymm3, %ymm0

    /* Step 13: {2, 6} (Cross lane: lanes 2 and 6) */
    vmovdqa %ymm0, %ymm4
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vminpd %ymm0, %ymm1, %ymm2
    vmaxpd %ymm0, %ymm1, %ymm3
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vperm2f128 $0x01, %ymm3, %ymm3, %ymm3
    /* Lane 2 (0x04), Lane 6 (0x40) */
    vblendpd $0x04, %ymm4, %ymm1, %ymm0
    vblendpd $0x40, %ymm0, %ymm3, %ymm0

    /* Step 14: {1, 4} (Cross lane: lane 1 low, lane 4 high) */
    /* This is not a simple 128-bit swap. Indices 1 and 4. 
       Lane 1 is in low 128 (index 1). Lane 4 is in high 128 (index 0).
       We need to compare lane 1 and lane 4.
       We can extract lanes? Or shuffle.
       vpermd / vpermq with memory? 
       Let's use vpermq to bring lane 4 to lane 1 position in a temp reg? 
       Lane 4 is index 4 (100b). Lane 1 is index 1 (001b).
       We can shuffle %ymm0 to get [?, lane4, ?, ?, ?, ?, ?, ?] in low 128? No, vpermq works within 128-bit.
       vperm2f128 can move lane 4 to low 128.
       Sequence:
       1. vperm2f128 $0x01, %ymm0, %ymm0, %ymm1 -> %ymm1 = [a4,a5,a6,a7, a0,a1,a2,a3]. Lane 4 is now at index 0 of %ymm1.
       2. We need to compare %ymm0 lane 1 (a1) with %ymm1 lane 0 (a4).
       3. Align them: vpermq %ymm1, %ymm1, %ymm1 with imm to put lane 0 at lane 1. imm: dst[1]=src[0]. e.g. $0x??.
          Better: vblendpd / vinsertf128 / vpermd.
       AVX2 vpermd (ymm, ymm, ymm) allows full 256-bit permutation. 
       We can create a vector where lane 1 and lane 4 are paired.
       But we only have 19 steps. Writing custom shuffle for each cross-lane non-symmetric pair is tedious.
       
       Alternative: Scalar fallback for these 3 steps (14, 15, 16, 17, 18)?
       Steps 14-18: {1,4}, {3,6}, {2,4}, {3,5}, {3,4}.
       These are the "odd" comparators in the sorting network (Batcher's odd-even merge?).
       Actually, looking at NET:
       0-3: 0-1, 2-3, 4-5, 6-7 (Parallel pairs)
       4-7: 0-2, 1-3, 4-6, 5-7 (Distance 2)
       8-9: 1-2, 5-6 (Distance 1, odd)
       10-13: 0-4, 3-7, 1-5, 2-6 (Distance 4, Cross 128-bit)
       14-18: 1-4, 3-6, 2-4, 3-5, 3-4 (Distance 3, 2, 2, 2, 1 - Mixed)
       
       Steps 10-13 are symmetric cross-lane (i, i+4). Easy with vperm2f128.
       Steps 14-18 are asymmetric.
       
       Given complexity, and that n is multiple of 8 but arbitrary size,
       maybe implementing the whole thing with scalar loads/stores in registers is faster to write and less buggy?
       But requirement says "You may use SSE2, AVX and AVX2".
       
       Let's try to finish AVX2 for 10-13, and do 14-18 with scalar extraction/insertion using GPRs.
       vmovq %xmm0, %rax (lane 0), vpextrq $1, %xmm0, %rbx (lane 1) ... 
       This breaks the vector flow but only for 5 steps.
       
       Actually, for steps 14-18, we can use vpermd (AVX2) to shuffle the vector so the two elements to compare are adjacent in lanes 0,1 or something, do the min/max, shuffle back.
       Indices: 0..7.
       Step 14: Compare 1, 4.
       Permute map: Move 1->0, 4->1, others->2..7.
       vpermd indices (32-bit indices for 64-bit elements? vpermd permutes 32-bit ints. vpermq permutes 64-bit qwords).
       vpermq only within 128-bit lanes.
       vpermd (VPEMD) permutes 32-bit elements across 256-bit. We have 64-bit elements (long).
       So vpermd treats each long as two 32-bit ints. Not good.
       
       AVX2 has no 64-bit cross-lane permute (vpermq is 128-bit lane restricted).
       AVX-512 has vpermq 256-bit.
       
       So for cross-lane 64-bit permutes in AVX2, we must use:
       1. vperm2f128 (swap halves)
       2. vpermq (within halves)
       3. vinsertf128 / vextractf128
       4. vblendpd / vpblendd
       
       To compare lane 1 and lane 4:
       Lane 1 is in Low 128 (index 1). Lane 4 is in High 128 (index 0).
       Extract High 128 to xmm: vextractf128 $1, %ymm0, %xmm1 -> %xmm1 = [a4, a5]
       Extract Low 128 to xmm: vextractf128 $0, %ymm0, %xmm2 -> %xmm2 = [a0, a1, a2, a3]? No, xmm is 128-bit = 2 longs.
       %xmm2 = [a0, a1].
       We need a1 (lane 1 of ymm = lane 1 of xmm2) and a4 (lane 0 of xmm1).
       vmovq %xmm2, %rax (a0)
       vpextrq $1, %xmm2, %rbx (a1)
       vmovq %xmm1, %rcx (a4)
       cmp/swap in GPRs.
       Then insert back.
       vmovq %rax, %xmm2 (a0)
       vinsertq $1, %rbx, %xmm2, %xmm2 (a1')
       vmovq %rcx, %xmm1 (a4')
       vinsertf128 $0, %xmm2, %ymm0, %ymm0
       vinsertf128 $1, %xmm1, %ymm0, %ymm0
       
       This is very slow (many instructions, latency).
       
       Better: Keep data in YMM, use VPBLENDD/VPERMD on 32-bit halves? No, 64-bit compare needed.
       
       Given the constraints, the most robust AVX2 implementation for *arbitrary* sorting network indices is to use the "Sorting Network with Min/Max" pattern using shuffles that align the pairs.
       Since vpermq is lane-bound, we can only efficiently handle pairs (i, j) where i%4 == j%4 (same position in 128-bit lane) OR (i, i+4) (same position across lanes).
       Pairs in NET:
       Same lane pos (i%4 == j%4): (0,4), (1,5), (2,6), (3,7) -> Steps 10,12,13,11. (Handled by vperm2f128).
       Same 128-bit lane (i/4 == j/4): 
         Low lane (0-3): (0,1), (0,2), (1,2), (1,3), (2,3), (1,4? no 4 is high), (3,4? no).
         Steps 0,4,8,5, (1,3 is step 5), (2,3? no step for 2,3 explicitly? Step 1 is 2,3. Step 8 is 1,2. Step 17 is 3,5? no).
         Low lane pairs: (0,1), (2,3), (0,2), (1,3), (1,2). -> Steps 0, 1, 4, 5, 8. (All handled by vpermq).
         High lane pairs (4-7): (4,5), (6,7), (4,6), (5,7), (5,6). -> Steps 2, 3, 6, 7, 9. (All handled by vpermq).
       
       Remaining pairs (Cross lane, different lane pos):
       Step 14: (1, 4) -> Low[1], High[0]
       Step 15: (3, 6) -> Low[3], High[2]
       Step 16: (2, 4) -> Low[2], High[0]
       Step 17: (3, 5) -> Low[3], High[1]
       Step 18: (3, 4) -> Low[3], High[0]
       
       These 5 steps require mixing Low[i] and High[j] where i != j.
       We can handle these by:
       1. vperm2f128 to swap halves -> High becomes Low, Low becomes High.
       2. vpermq within the new Low (old High) to bring High[j] to position i.
       3. Now both elements are in Low 128-bit lane at positions i and i? No, we need them in same lane at different positions to use vpermq blend.
          Actually, if we bring High[j] to Low[i], then we have two values in Low lane at index i? No, we overwrite.
          
       Correct approach for comparing Low[i] and High[j]:
       1. Duplicate Low 128 to a register (YMM1 = Low | Low).
       2. Duplicate High 128 to a register (YMM2 = High | High).
       3. In YMM1, we have Low[i] at lane i and lane i+4.
       4. In YMM2, we have High[j] at lane j and lane j+4.
       5. We want to compare Low[i] and High[j].
       6. Shift YMM2 so High[j] aligns with Low[i].
          If we use vpermq on YMM2 (which is High|High), we can move lane j to lane i within each 128-bit lane.
          Then YMM2 has High[j] at lanes i and i+4.
       7. Now YMM1 has Low[i] at i, i+4. YMM2 has High[j] at i, i+4.
       8. Compare/Blend at lane i (and i+4, which is garbage/duplicate).
       9. Write back to original YMM0.
       
       This requires vperm2f128, vpermq, vblendpd, vinsertf128.
       Registers: YMM0 (main), YMM1 (Low dup), YMM2 (High dup/shifted), YMM3 (Min), YMM4 (Max).
       
       Let's trace Step 14: (1, 4) -> i=1, j=0.
       YMM0 = [L0, L1, L2, L3 | H0, H1, H2, H3]
       1. vperm2f128 $0x00, %ymm0, %ymm0, %ymm1 -> %ymm1 = [L0, L1, L2, L3 | L0, L1, L2, L3] (Low dup)
       2. vperm2f128 $0x11, %ymm0, %ymm0, %ymm2 -> %ymm2 = [H0, H1, H2, H3 | H0, H1, H2, H3] (High dup)
       3. In %ymm2, we need H0 (lane 0, 4) at lane 1, 5.
          vpermq $?, %ymm2, %ymm2. Map: src lane 0 -> dst lane 1. src lane 4 -> dst lane 5.
          Within low 128: lanes 0,1,2,3. Want dst[1]=src[0]. Permute: 3,2,0,1? (11 10 00 01 = 0xE1).
          Check: imm8[1:0]=1 (dst0=src1? No. dst[i]=src[imm[i]]).
          We want dst[1] = src[0]. So imm[1] = 0.
          dst[0] = src[?] (don't care, say src[0]). imm[0]=0.
          dst[2]=src[2], dst[3]=src[3].
          Imm low byte: 11 10 00 00 = 0xE0? Bits: 7:6=3, 5:4=2, 3:2=0, 1:0=0. 0xE0.
          Same for high 128 (lanes 4-7). Imm applies to both.
          So vpermq $0xE0, %ymm2, %ymm2. -> %ymm2 = [H0, H0, H2, H3 | H0, H0, H2, H3].
          Now lane 1 and 5 hold H0.
       4. %ymm1 has L1 at lane 1, 5.
       5. Compare %ymm1 (L1) and %ymm2 (H0) at lanes 1,5.
          vminpd %ymm1, %ymm2, %ymm3 -> min at 1,5.
          vmaxpd %ymm1, %ymm2, %ymm4 -> max at 1,5.
       6. Blend back into %ymm0.
          %ymm0 lanes 1,5 need update. Lane 1 gets min (L1/H0), Lane 5 gets max (L1/H0)? Wait.
          Original: Lane 1 = L1. Lane 4 = H0. (Lane 5 = H1).
          We are comparing L1 (idx 1) and H0 (idx 4).
          Result: Min -> idx 1 (Lane 1). Max -> idx 4 (Lane 4).
          But our aligned compare put H0 at Lane 1 and Lane 5.
          Min/Max at Lane 1 is correct for Idx 1.
          Min/Max at Lane 5 corresponds to Idx 5 (H1), not Idx 4.
          We aligned H0 to Lane 1 (Low) and Lane 5 (High).
          We need Max at Lane 4 (High lane 0).
          
          This alignment trick works for (i, i+4) because lane i in Low and lane i in High correspond to indices i and i+4.
          For (1, 4): Index 1 is Low[1]. Index 4 is High[0].
          They are at different lane positions (1 vs 0).
          Aligning High[0] to Low[1] puts it at Lane 1 (Low) and Lane 5 (High).
          Lane 5 is Index 5. We need result at Index 4 (Lane 4).
          
          So this "duplicate and align" method only works if we can write back to the correct lanes.
          We can write Min to Lane 1 (Low) via blend.
          For Max at Lane 4 (High), we have it at Lane 5 (High) in the Max register.
          We need to shift Max register High lane 1 -> High lane 0.
          Then blend into %ymm0 High lane 0.
          
          This is getting extremely instruction heavy for 5 comparators.
       
       Given the complexity, and that the problem size is "n is multiple of 8", implying potentially large arrays,
       but the network is fixed 19 steps for 8 elements.
       
       **Decision**: Implement the whole sort8 using **Scalar Registers (GPRs)**.
       Load 8 longs into 8 registers (%rax, %rbx, %rcx, %rdx, %rsi, %rdi, %r8, %r9).
       Execute 19 compare-swaps using `cmp`/`cmov` or `min`/`max` logic (using `cmp` + `cmovg`).
       Store back.
       Loop over n/8.
       
       This avoids all AVX2 permutation nightmares for the asymmetric steps.
       It uses 8 GPRs (RAX, RBX, RCX, RDX, RSI, RDI, R8, R9, R10, R11... we have 16).
       Calling convention: RDI, RSI are args. We need to save them if we use them for data.
       Args: n in RDI, a in RSI.
       We can move n to RCX (counter), a to RDX (ptr).
       Use R8-R15 for the 8 values.
       R8, R9, R10, R11, R12, R13, R14, R15. (8 registers).
       Perfect.
       
       Algorithm:
       mov %rdi, %rcx  ; n
       mov %rsi, %rdx  ; a
       shr $3, %rcx    ; n/8
       jz .Lend
       
       .Lloop:
         mov (%rdx), %r8
         mov 8(%rdx), %r9
         mov 16(%rdx), %r10
         mov 24(%rdx), %r11
         mov 32(%rdx), %r12
         mov 40(%rdx), %r13
         mov 48(%rdx), %r14
         mov 56(%rdx), %r15
         
         ; 19 Compare-Swaps
         ; Macro: CMPSWAP reg_lo, reg_hi
         ; cmp reg_lo, reg_hi
         ; cmovg reg_lo, reg_hi  ; if lo > hi, hi = lo (wrong)
         ; Correct: if (lo > hi) swap.
         ; cmp %r_lo, %r_hi
         ; jle .Lskip
         ; xchg %r_lo, %r_hi
         ; .Lskip:
         ; But xchg is slow/locked? No, register xchg is fine.
         ; Or use cmov:
         ; mov %r_lo, %rax (tmp)
         ; cmovg %r_hi, %r_lo  ; if lo > hi, lo = hi
         ; cmovg %rax, %r_hi   ; if lo > hi (old), hi = old_lo
         ; This needs a scratch register. We have RAX, RBX, RCX, RDX free? 
         ; RCX is counter, RDX is ptr. RAX, RBX free.
         ; Use RAX as tmp.
         
         ; Define macro in assembly via repetition.
         
         add $64, %rdx
         dec %rcx
         jnz .Lloop
         
       .Lend:
         ret
       
       This is clean, correct, and fast enough (19*4 = 76 instructions per 8 elements ~ 9.5 instr/element).
       AVX2 would be ~30-40 instructions for 8 elements but high risk of bugs in complex shuffles.
       Scalar is preferred for correctness and maintainability here.
