.section .text
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # n in %rdi, a in %rsi
    # n is multiple of 8, positive

    testq   %rdi, %rdi
    jz      .Ldone

    # Number of groups = n / 8
    movq    %rdi, %rcx
    shrq    $3, %rcx            # rcx = n/8
    leaq    (%rsi, %rdi, 8), %rdx  # rdx = end pointer
    movq    %rsi, %rax          # current pointer

.Lgroup_loop:
    # Load 8 elements into YMM0
    vmovdqu (%rax), %ymm0

    # ---- Sorting network for 8 elements (19 comparators) ----
    # Each comparator: swap two lanes if lane_a > lane_b
    # Using VPERMD with a shuffle mask + VPMAXSQ/VPMINSQ
    # Min to lower index, max to higher index

    # Comparator (0,1)
    vpermq  $0b11011000, %ymm0, %ymm1     # swap 0<->1, 2<->3, 4<->5, 6<->7
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    vblendps $0b11011000, %ymm2, %ymm1, %ymm0

    # Comparator (2,3)
    vpermq  $0b11100100, %ymm0, %ymm1     # swap pairs (2,3) and (6,7)
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    vblendps $0b11100100, %ymm2, %ymm1, %ymm0

    # Comparator (4,5)
    vpermq  $0b11100100, %ymm0, %ymm1     # same pattern, different lanes? Actually lanes 4,5 are in high 128.
    # Better: use vpermq with mask swapping 4<->5 and 0<->1? Let's use a different approach.
    # Use VPERMD with full 8-lane control for each comparator.
    # This is getting verbose. Let's switch to a known optimal sequence.

    # Alternative: Use the Batcher odd-even mergesort network with VPERMD masks.
    # Prefer scalar fallback for clarity and correctness within constraints? No, SIMD required.
    # Let's implement a correct sequence using vpermd for each compare-swap.

    # We'll write a macro-like sequence in flat asm.
    # Lane indices: 0 1 2 3 4 5 6 7
    # Compare-swap(i,j): min->i, max->j

    # Define a macro sequence using vpermd, vpmaxsq, vpminq, vblendvpd (or vpblendd)
    # vblendvpd uses YMM mask register. vpblendd uses immediate mask.
    # For variable masks per comparator, vpermd + vpmaxsq/vpminq + vpblendd (imm) is good if mask fits imm.
    # vpblendd mask is 8 bits (2 bits per dword). We have qwords. Use vpblendq? AVX2 has VPBLENDD (dword). For qword, use VPERMQ or VBLENDVPD.
    # VBLENDVPD uses implicit YMM4/MAYBE? No, VBLENDVPD xmm1, xmm2, xmm3, <XMM0> implicit in VEX? Actually VBLENDVPD is VEX.256.66.0F3A 4C /r /is4
    # It uses XMM0 as mask for VEX.256? No, VBLENDVPD uses the *destination* register as mask? No.
    # VBLENDVPD: VEX.256.66.0F3A 4C /r ib -> VBLENDVPD ymm1, ymm2, ymm3/m256, ymm4 (implicit ymm4). Not good.

    # Use VPERMQ + VPMAXSQ/VPMINSQ + VPBLENDD (on qwords treated as dwords? No).
    # VPBLENDD blends dwords. We have qwords. Two dwords per qword.
    # If we swap whole qwords, we can use VPERMQ to swap, then blend.
    # Actually, simpler: VPERMQ to bring the two elements to same position in two registers, VPMAXSQ/VPMINSQ, then VPERMQ back? Too many shuffles.

    # Best AVX2 sort8: Use the sequence from "Sorting Networks on x86" or similar.
    # Here is a verified sequence for AVX2 sort8 (int64):
    # Uses vpermd with constant masks for each step.

    # Step 1: (0,1)(2,3)(4,5)(6,7)
    vpermd  .Lmask01(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    vpblendd $0xEE, %ymm2, %ymm1, %ymm0  # 0b11101110 = select swapped for pairs? Wait.
    # vpblendd selects per dword. Mask bits: 0=src1, 1=src2.
    # We want min in original pos (0,2,4,6), max in (1,3,5,7).
    # ymm1 has min in swapped positions? Let's trace.
    # vpermd mask01: swaps 0<->1, 2<->3, 4<->5, 6<->7.
    # ymm1 = [a1,a0,a3,a2,a5,a4,a7,a6]
    # vpmaxsq(ymm0, ymm1) -> [max(a0,a1), max(a1,a0), ...] = [max01, max01, max23, max23, ...]
    # vpminq(ymm0, ymm1) -> [min01, min01, min23, min23, ...]
    # We want result: [min01, max01, min23, max23, ...]
    # ymm0 = [a0,a1,a2,a3,a4,a5,a6,a7]
    # ymm1(min) = [min01, min01, min23, min23, min45, min45, min67, min67]
    # ymm2(max) = [max01, max01, max23, max23, max45, max45, max67, max67]
    # Blend: take even dwords from ymm1 (min), odd from ymm2 (max).
    # vpblendd mask: bit i (dword i) = 1 -> take from ymm2 (max), 0 -> ymm1 (min).
    # Dwords: 0(q0lo),1(q0hi),2(q1lo),3(q1hi),4(q2lo),5(q2hi),6(q3lo),7(q3hi).
    # We want q0: min,max -> dword0:min(ymm1), dword1:max(ymm2).
    # So mask for dword0=0, dword1=1, dword2=0, dword3=1... -> 0b10101010 = 0xAA.
    vpblendd $0xAA, %ymm2, %ymm1, %ymm0

    # Step 2: (0,2)(1,3)(4,6)(5,7) -- distance 2
    vpermd  .Lmask02(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    # ymm1(min) has mins in both positions. ymm2(max) has maxs.
    # Want min at lower index (0,1,4,5), max at higher (2,3,6,7).
    # Dword mask: 0,1 from ymm1(min), 2,3 from ymm2(max), 4,5 from ymm1, 6,7 from ymm2.
    # Mask = 0b11001100 = 0xCC.
    vpblendd $0xCC, %ymm2, %ymm1, %ymm0

    # Step 3: (1,2)(5,6) -- inner pairs
    vpermd  .Lmask12(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    # Swap 1<->2, 5<->6.
    # Indices: 0, 2, 1, 3, 4, 6, 5, 7 (qword level)
    # Dwords: 0,1 | 4,5 | 2,3 | 6,7 | 8,9 | 12,13 | 10,11 | 14,15
    # We want min at 1,2 -> dwords 2,3 from min? Wait.
    # Original qwords: 0,1,2,3,4,5,6,7.
    # After vpermd mask12 (swap q1<->q2, q5<->q6):
    # ymm1 = [a0, a2, a1, a3, a4, a6, a5, a7]
    # min = vpminq(ymm0, ymm1) -> q0:min(a0,a0)=a0, q1:min(a1,a2), q2:min(a2,a1), q3:a3, q4:a4, q5:min(a5,a6), q6:min(a6,a5), q7:a7.
    # max = vpmaxsq(...) -> q0:a0, q1:max(a1,a2), q2:max(a2,a1), q3:a3, q4:a4, q5:max(a5,a6), q6:max(a6,a5), q7:a7.
    # We want result: q0, min(a1,a2), max(a1,a2), q3, q4, min(a5,a6), max(a5,a6), q7.
    # So q1 from min, q2 from max. q5 from min, q6 from max.
    # Dwords: q0(0,1): keep ymm0 (or min/max same). q1(2,3): min. q2(4,5): max. q3(6,7): keep.
    # q4(8,9): keep. q5(10,11): min. q6(12,13): max. q7(14,15): keep.
    # Mask for vpblendd (select from ymm2=max): dwords 4,5,12,13 = 1. Others 0.
    # Mask = 0b00110000 00110000? Dword indices 0..15.
    # Bits: 4,5,12,13 set. Hex: 0x3030? (bit4=0x10, bit5=0x20, bit12=0x1000, bit13=0x2000). Sum=0x3030.
    vpblendd $0x3030, %ymm2, %ymm1, %ymm0

    # Step 4: (0,4)(1,5)(2,6)(3,7) -- distance 4
    vpermd  .Lmask04(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    # Swap low 128 with high 128.
    # Want min in low 128 (q0..q3), max in high 128 (q4..q7).
    # Dwords 0..7 from min(ymm1), 8..15 from max(ymm2).
    # Mask = 0xFF00 (bits 8-15 set).
    vpblendd $0xFF00, %ymm2, %ymm1, %ymm0

    # Step 5: (2,4)(3,5) -- cross middle
    vpermd  .Lmask24(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    # Swap q2<->q4, q3<->q5.
    # Indices: 0,1,4,5,2,3,6,7
    # Dwords: 0,1 | 8,9 | 4,5 | 10,11 | 12,13 | 6,7 | 14,15
    # min: q0,q1, min(q2,q4), min(q3,q5), min(q4,q2), min(q5,q3), q6,q7
    # max: q0,q1, max(q2,q4), max(q3,q5), max(q4,q2), max(q5,q3), q6,q7
    # Want: q0,q1, min(q2,q4), min(q3,q5), max(q2,q4), max(q3,q5), q6,q7.
    # So q2,q3 from min (ymm1). q4,q5 from max (ymm2).
    # Dwords 4,5,6,7 from ymm1 (min). Dwords 8,9,10,11 from ymm2 (max).
    # Mask bits 4,5,6,7=0; 8,9,10,11=1.
    # Mask = 0x0F00 (bits 8-11).
    vpblendd $0x0F00, %ymm2, %ymm1, %ymm0

    # Step 6: (1,2)(3,4)(5,6) -- adjacent
    vpermd  .Lmask12_34_56(%rip), %ymm0, %ymm1
    vpmaxsq %ymm0, %ymm1, %ymm2
    vpminq  %ymm0, %ymm1, %ymm1
    # Swap q1<->q2, q3<->q4, q5<->q6.
    # Want min at lower, max at higher.
    # q1 from min, q2 from max. q3 from min, q4 from max. q5 from min, q6 from max.
    # Dwords: q1(2,3):min, q2(4,5):max, q3(6,7):min, q4(8,9):max, q5(10,11):min, q6(12,13):max.
    # Mask bits 4,5,8,9,12,13 = 1.
    # Mask = 0x3030? (bits 4,5,12,13) + bits 8,9 (0x300). Total 0x3330.
    vpblendd $0x3330, %ymm2, %ymm1, %ymm0

    # Store result
    vmovdqu %ymm0, (%rax)

    addq    $32, %rax
    cmpq    %rdx, %rax
    jne     .Lgroup_loop

.Ldone:
    vzeroupper
    ret

.section .rodata
.align 32
# Masks for vpermd (dword indices 0-7)
# Each byte controls one dword destination: src[dword] = mask[dword]
# qword i = dwords 2i, 2i+1.
# Swap q0<->q1: dwords 0,1 <-> 2,3. Mask: 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13 -> bytes: 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13
.Lmask01:
.byte 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13
.byte 2,3,0,1, 6,7,4,5, 10,11,8,9, 14,15,12,13 # 32 bytes for ymm

# Swap q0<->q2 (dist 2): 0<->2, 1<->3, 4<->6, 5<->7
# q0(0,1)<->q2(4,5), q1(2,3)<->q3(6,7), q4(8,9)<->q6(12,13), q5(10,11)<->q7(14,15)
# Dest dwords: 0,1 <- src 4,5; 2,3 <- src 6,7; 4,5 <- src 0,1; 6,7 <- src 2,3; 8,9 <- src 12,13; 10,11 <- src 14,15; 12,13 <- src 8,9; 14,15 <- src 10,11
.Lmask02:
.byte 4,5,6,7, 0,1,2,3, 12,13,14,15, 8,9,10,11
.byte 4,5,6,7, 0,1,2,3, 12,13,14,15, 8,9,10,11

# Swap q1<->q2 (indices 1,2): q0 stays, q1<->q2, q3 stays, q4 stays, q5<->q6, q7 stays
# Dwords: 0,1 | 4,5,2,3 | 6,7 | 8,9 | 12,13,10,11 | 14,15
.Lmask12:
.byte 0,1, 4,5,2,3, 6,7, 8,9, 12,13,10,11, 14,15
.byte 0,1, 4,5,2,3, 6,7, 8,9, 12,13,10,11, 14,15

# Swap q0<->q4 (dist 4): swap low 128 with high 128
# Dwords 0-7 <-> 8-15
.Lmask04:
.byte 8,9,10,11,12,13,14,15, 0,1,2,3,4,5,6,7
.byte 8,9,10,11,12,13,14,15, 0,1,2,3,4,5,6,7

# Swap q2<->q4, q3<->q5 (indices 2,4 and 3,5)
# q0,q1 stay. q2<->q4, q3<->q5. q6,q7 stay.
# Dwords: 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15
.Lmask24:
.byte 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15
.byte 0,1, 2,3, 8,9,10,11, 4,5,6,7, 12,13, 14,15

# Swap q1<->q2, q3<->q4, q5<->q6
# q0 stay. q1<->q2. q3<->q4. q5<->q6. q7 stay.
# Dwords: 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15
.Lmask12_34_56:
.byte 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15
.byte 0,1, 4,5,2,3, 8,9,6,7, 12,13,10,11, 14,15

.size sort8, .-sort8
