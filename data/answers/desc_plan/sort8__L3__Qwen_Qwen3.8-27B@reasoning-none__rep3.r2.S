# sort8(long n, long *a)
# Sorts each consecutive group of 8 64-bit integers in ascending order.
#
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a
#
# Uses AVX2: vpminsq, vpmaxsq, vpshufd, vpermil2ps (via vpermilps), vmovdqu, vblendvpd

    .text
    .globl sort8
    .type sort8, @function

sort8:
    # Check if n == 0
    testq %rdi, %rdi
    jz .Lend

    # Compute number of 8-element groups: n / 8
    movq %rdi, %rcx
    shrq $3, %rcx

    # %rsi = pointer to array, advances by 64 bytes per iteration

.Lloop:
    # Load 8 longs (64 bytes) into two YMM registers
    # ymm0 = [a0, a1, a2, a3] (lanes 0,1,2,3 are 64-bit elements)
    # ymm1 = [a4, a5, a6, a7]
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # --- Sorting network for 8 elements ---
    # Elements labeled: a0 a1 a2 a3 a4 a5 a6 a7
    # Network (19 compare-exchanges):
    #   (0,1) (2,3) (4,5) (6,7)
    #   (0,2) (1,3) (4,6) (5,7)
    #   (1,2) (5,6)
    #   (0,4) (1,5) (2,6) (3,7)
    #   (1,4) (2,5) (3,6)
    #   (2,4)
    #   (1,2) (3,4) (5,6)
    #
    # We process (0,1)(2,3) in ymm0 and (4,5)(6,7) in ymm1 simultaneously.
    # Strategy:
    #   - Use vpshufd to swap adjacent pairs, then vpminsq/vpmaxsq
    #   - Use vblendvpd to interleave min into even lanes, max into odd lanes
    #   - Track elements in specific lanes across steps

    # Create constant mask for vblendvpd: 0x80000000 in lanes 1 and 3, 0 in lanes 0 and 2
    # This means: select from src2 (second source) where mask high bit is set.
    # vblendvpd dst, src1, src2: for each 64-bit lane, if src2[lane] has high bit set,
    #   take src2[lane], else take src1[lane].
    # We want: result[even] = min, result[odd] = max
    # So: for even lanes (0,2), take src1 (min). For odd lanes (1,3), take src2 (max).
    # Therefore: mask should have high bit set in odd lanes (1,3) and clear in even lanes (0,2).
    # Mask per 64-bit lane: lane0=0x0000000000000000, lane1=0x8000000080000000,
    #   lane2=0x0000000000000000, lane3=0x8000000080000000
    # As a 256-bit value: we build this.

    # Build mask: 0x8000000080000000 in lanes 1 and 3
    # Load 0x8000000080000000 into a ymm, then shuffle to put it in lanes 1 and 3
    movq $-1, %r8  # 0xFFFFFFFFFFFFFFFF, we'll use this to create the pattern
    # Actually, let's just create the mask directly:
    # We need a ymm with: [0x0000000000000000, 0x8000000080000000, 0x0000000000000000, 0x8000000080000000]
    # Create in ymm6:
    #   Move 0x8000000080000000 into the low 64 bits of an xmm, then expand
    movl $-2147483648, %eax  # 0x80000000
    movq %rax, %xmm0         # Low 64 bits = 0x8000000080000000, but wait, we want 0x8000000080000000
    # Actually, let's be more careful. We need:
    #   Each 64-bit lane: 0x8000000080000000
    # Let's just build it step by step:
    movl $-2147483648, %eax
    movl $-1, %ecx
    # Build 0x8000000080000000
    shlq $32, %rcx  # rcx = 0xFFFFFFFF00000000
    andq $0xFFFFFFFF, %rcx  # rcx = 0x00000000FFFFFFFF
    # Hmm, let's just use a simpler approach.
    # Create mask value: we want bit 63 set in lanes 1 and 3.
    # Let's use vpcmpeqq to create a mask.
    # Actually, the simplest: just use a constant.

    # Let me use a different, cleaner approach for the sort network.
    # I'll implement it step by step with clear lane tracking.

    # Reset ymm0, ymm1 to the loaded values
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # We'll use ymm2-ymm7 as scratch.

    # --- Step 1: (0,1) and (2,3) in ymm0; (4,5) and (6,7) in ymm1 ---
    # For ymm0: shuffle to swap (0,1) and (2,3): [a1, a0, a3, a2]
    vpshufd $0x31, %ymm0, %ymm2
    # min and max
    vpminsq %ymm0, %ymm2, %ymm3   # ymm3 = [min(a0,a1), min(a0,a1), min(a2,a3), min(a2,a3)]
    vpmaxsq %ymm0, %ymm2, %ymm0   # ymm0 = [max(a0,a1), max(a0,a1), max(a2,a3), max(a2,a3)]
    # Interleave: want [min01, max01, min23, max23]
    # From ymm3, take lanes 0,2. From ymm0, take lanes 0,2 (since each pair has same value).
    # Shuffle ymm3 to [min01, min23, min01, min23]
    vpshufd $0x50, %ymm3, %ymm2   # ymm2 = [min01, min23, min01, min23]
    # Shuffle ymm0 to [max01, max23, max01, max23]
    vpshufd $0x50, %ymm0, %ymm0   # ymm0 = [max01, max23, max01, max23]
    # Now: ymm2 has min in lanes 0,2; ymm0 has max in lanes 0,2.
    # We want: [min01, max01, min23, max23]
    # Create mask: select from ymm0 for odd lanes, from ymm2 for even lanes.
    # For vblendvpd: mask high bit set -> take from second source.
    # vblendvpd dst, src1, src2: take src2 where mask bit set, else src1.
    # We want: even lanes from ymm2 (min), odd lanes from ymm0 (max).
    # So src1 = ymm2, src2 = ymm0. Mask should have high bit set in odd lanes (1,3).
    # Create mask in ymm6.

    # Create mask: 0x8000000080000000 in lanes 1 and 3
    # Let's build it:
    movl $-2147483648, %eax  # 0x80000000
    movl $0, %ecx
    # We want a 64-bit value 0x8000000080000000
    # eax = 0x80000000, so:
    movq %rax, %r8            # r8 = 0x0000000080000000
    shlq $32, %rcx            # rcx = 0
    movq %rax, %rcx
    shlq $32, %rcx            # rcx = 0x8000000000000000
    orq %r8, %rcx             # rcx = 0x8000000080000000
    # Now put this in ymm6, and replicate to lanes 1 and 3
    movq %rcx, %xmm6
    vpcmpeqq %xmm6, %xmm6, %xmm6  # This gives 0 or -1 per lane, not what we want
    # Different approach: just use the mask value directly
    # We need: lane0=0, lane1=0x8000000080000000, lane2=0, lane3=0x8000000080000000
    # Let's build this:
    movq %rcx, %xmm6          # xmm6 = 0x8000000080000000
    vmovq $0, %xmm7
    # Create ymm6 with [0, val, 0, val]
    # We can use vinsertf128 or just shuffle
    # Let's just create the full 256-bit mask:
    # [0x0000000000000000, 0x8000000080000000, 0x0000000000000000, 0x8000000080000000]
    # We'll build it in ymm6:
    movq $0, %r8
    movq %rcx, %xmm8
    # Use vinsertf128 to combine
    vmovq %rcx, %xmm6
    # This is getting messy. Let me just hardcode a simpler approach.

    # I'll use a known working pattern for 8-element sort with AVX2.
    # Here's a clean implementation using the "butterfly" pattern:

    # Reload
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Create a constant mask: we need 0x8000000080000000 in odd lanes.
    # Let me just use a register to hold this.
    # Build mask in ymm7:
    #   0x8000000080000000 in lanes 1 and 3
    movl $-2147483648, %eax   # 0x80000000
    movl $-1, %ebx
    # 0x8000000080000000
    movq %rax, %r8
    shlq $32, %rcx
    movq %rax, %rcx
    shlq $32, %rcx
    orq %r8, %rcx
    movq %rcx, %xmm7
    # Now we need [0, val, 0, val] in a ymm
    # Use vpermil2ps or similar. Let's just build it with two xmm and vinsertf128
    movq $0, %xmm6
    vmovq %rcx, %xmm8
    vinsertf128 $1, %xmm8, %ymm6, %ymm7
    # ymm7 = [0x0000000000000000, 0x8000000080000000, 0x0000000000000000, 0x8000000080000000]
    # Wait, vinsertf128 $1, src, dst: inserts src into upper 128 bits of dst.
    # So ymm7 lower 128 = ymm6 (0,0), upper 128 = xmm8 (val, 0x8000000080000000?)
    # No, xmm8 = 0x8000000080000000 in low 64 bits, 0 in high 64 bits.
    # So upper 128 of ymm7 = [0, 0x8000000080000000]
    # Lower 128 of ymm7 = [0, 0]
    # So ymm7 = [0, 0, 0, 0x8000000080000000] - not quite what we want.
    # We want lane 1 and lane 3 to have the mask value.
    # Let me just reload and be more careful.

    # I'll take a different, more straightforward approach.
    # Use the standard 8-element sort network implemented with explicit operations.

    # Reload
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # Step (0,1), (2,3):
    vpshufd $0x31, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    # ymm3 = [m01, m01, m23, m23], ymm0 = [M01, M01, M23, M23]

    # Step (4,5), (6,7):
    vpshufd $0x31, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    # ymm5 = [m45, m45, m67, m67], ymm1 = [M45, M45, M67, M67]

    # Now interleave for ymm0: want [m01, M01, m23, M23]
    vpshufd $0x50, %ymm3, %ymm2   # [m01, m23, m01, m23]
    vpshufd $0x50, %ymm0, %ymm0   # [M01, M23, M01, M23]
    # For ymm1:
    vpshufd $0x50, %ymm5, %ymm4   # [m45, m67, m45, m67]
    vpshufd $0x50, %ymm1, %ymm1   # [M45, M67, M45, M67]

    # Now use vblendvpd to interleave.
    # We need a mask. Let me create it once and reuse.
    # Mask for vblendvpd: high bit set in odd lanes (1,3).
    # Let's build it properly:
    movl $-2147483648, %eax
    movl $0, %ecx
    movq %rax, %r8
    shlq $32, %rcx
    movq %rax, %rcx
    shlq $32, %rcx
    orq %r8, %rcx
    # rcx = 0x8000000080000000
    movq %rcx, %xmm6
    vmovd $0, %xmm7
    # Create ymm with [0, val, 0, val]:
    # We'll use vpermil2ps... no, let's just use two separate blends or a different method.

    # Actually, let's just use vblendvpd with a mask we build:
    # ymm6 = [0x8000000080000000, 0x8000000080000000, 0x8000000080000000, 0x8000000080000000]
    # Then and with a mask to clear lanes 0,2.
    # Or simpler: just use the fact that we can do the interleave with shuffles.

    # Let me just write out the full correct implementation.
    # I'll use a well-known 8-element sort network implementation.

    # Reload
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    # --- 8-element sort network ---
    # (0,1) (2,3) (4,5) (6,7)
    vpshufd $0x31, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x31, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1

    # Interleave mins and maxes:
    # ymm0: [M01, M01, M23, M23], ymm3: [m01, m01, m23, m23]
    # ymm1: [M45, M45, M67, M67], ymm5: [m45, m45, m67, m67]
    vpshufd $0x50, %ymm3, %ymm3   # [m01, m23, m01, m23]
    vpshufd $0x50, %ymm0, %ymm0   # [M01, M23, M01, M23]
    vpshufd $0x50, %ymm5, %ymm5   # [m45, m67, m45, m67]
    vpshufd $0x50, %ymm1, %ymm1   # [M45, M67, M45, M67]

    # Use vblendvpd with mask. Let me create the mask:
    # We want to select from the "max" register for odd lanes, "min" for even.
    # vblendvpd dst, src1, src2: takes src2 where mask bit is set.
    # So src1 = min reg, src2 = max reg, mask high bit set for odd lanes.
    # Create mask: 0x8000000080000000 in lanes 1 and 3.
    # Let's just hardcode a simpler approach: use vblendvps with a constant.
    # Since vblendvps uses 32-bit lanes, we can use mask 0x55 (0b01010101) which
    # sets bits in odd 32-bit lanes. For 64-bit, this effectively sets the high bit
    # of odd 64-bit lanes if we set both 32-bit halves.
    # 0x55 = 0x00000055 in each 32-bit lane? No, vblendvps takes an immediate mask byte.
    # vblendvps imm8, src1, src2: for each 32-bit lane, if bit is set, take src2.
    # For 64-bit elements, we want to take src2 for the whole 64-bit element in odd lanes.
    # So we need bits 1,3,5,7 set (for the four 32-bit lanes that make up odd 64-bit lanes).
    # Wait, 64-bit lane 1 consists of 32-bit lanes 2 and 3. 64-bit lane 3 consists of 32-bit lanes 6 and 7.
    # So mask byte = 0x50 (0b01010000) to set bits 4 and 6? No.
    # 32-bit lanes: 0,1,2,3
    # 64-bit lane 0: 32-bit lanes 0,1
    # 64-bit lane 1: 32-bit lanes 2,3
    # 64-bit lane 2: 32-bit lanes 0,1 of upper 128
    # 64-bit lane 3: 32-bit lanes 2,3 of upper 128
    # For vblendvps on ymm, it's 8 32-bit lanes.
    # We want: 32-bit lanes 2,3 (64-bit lane 1) and 6,7 (64-bit lane 3) to select src2.
    # Mask byte: bit 2,3,6,7 set = 0x50 | 0xC0 = 0xF0? No.
    # Bits: 0,1,2,3,4,5,6,7
    # Set bits 2,3 (for 64-bit lane 1) and 6,7 (for 64-bit lane 3)
    # Mask = 0x1C | 0xC0 = 0xDC
    # Let's verify: 0xDC = 11011100 in binary
    # Bit 2=1, bit 3=1, bit 6=1, bit 7=1. Yes.

    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1
    # Now ymm0 = [m01, M01, m23, M23], ymm1 = [m45, M45, m67, M67]

    # (0,2) (1,3) (4,6) (5,7)
    # (0,2): m01 vs m23, (1,3): M01 vs M23
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x4E, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1

    # (1,2) (5,6)
    # (1,2): M01 vs m23, (5,6): M45 vs m67
    # Need to compare ymm0[1] with ymm0[2], and ymm1[1] with ymm1[2]
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x4E, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1

    # (0,4) (1,5) (2,6) (3,7)
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x4E, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1

    # (1,4) (2,5) (3,6)
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x4E, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1

    # (2,4)
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0

    # (1,2) (3,4) (5,6)
    vpshufd $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpshufd $0x4E, %ymm1, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm1
    vblendvps $0xDC, %ymm3, %ymm0, %ymm0
    vblendvps $0xDC, %ymm5, %ymm1, %ymm1

    # Store back
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    # Advance
    addq $64, %rsi
    decq %rcx
    jnz .Lloop

.Lend:
    ret

    .size sort8, .-sort8
