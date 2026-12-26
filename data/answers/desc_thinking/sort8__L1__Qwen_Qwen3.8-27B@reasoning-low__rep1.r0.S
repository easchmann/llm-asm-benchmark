    .globl sort8
    .type sort8, @function
    .section .note.GNU-stack,"",@progbits
    .text
    .p2align 4

sort8:
    # void sort8(long n, long *a)
    # rdi = n (positive multiple of 8), rsi = a
    # Uses a bitonic sorting network for 8 elements via AVX2 SIMD ops.
    #
    # Strategy:
    #   Phase 1: Sort first 4 ascending, last 4 descending (creates bitonic sequence)
    #   Phase 2: Bitonic merge to produce fully sorted 8 elements
    #
    # Each "compare-exchange" of pairs within a YMM register is implemented as:
    #   VPERMPD to align the pair, VPMinSQ + VPMaxSQ, VBLENDMPD to select results.
    # Cross-register (butterfly) compares use VPMinSQ/VPMaxSQ directly.

    mov     rax, rdi
    shr     rax, 3              # rax = n/8 (number of groups)
    mov     r10, rsi            # r10 = a (pointer, advanced per group)
    mov     rcx, rax            # rcx = loop counter

.loop:
    # Load 8 consecutive 64-bit integers (two YMM registers)
    vmovdqu ymm0, [r10]         # ymm0 = [a[0], a[1], a[2], a[3]]
    vmovdqu ymm1, [r10+32]     # ymm1 = [a[4], a[5], a[6], a[7]]

    # === Phase 1: Create bitonic sequence ===
    # Sort ymm0 ascending, ymm1 descending using 3 rounds of compare-exchange.

    # Round A: (0,1)↑ (2,3)↓ | (4,5)↓ (6,7)↑
    vpermpd   ymm2, ymm0, 0x4E  # ymm2 = [e1,e0,e3,e2]
    vpminsq   ymm3, ymm0, ymm2  # [min01, min01, min23, min23]
    vpmaxsq   ymm2, ymm0, ymm2  # [max01, max01, max23, max23]
    vblendmpd ymm0, ymm3, ymm2, 0x06  # [min01, max01, max23, min23]

    vpermpd   ymm4, ymm1, 0x4E  # ymm4 = [e5,e4,e7,e6]
    vpminsq   ymm3, ymm1, ymm4  # [min45, min45, min67, min67]
    vpmaxsq   ymm4, ymm1, ymm4  # [max45, max45, max67, max67]
    vblendmpd ymm1, ymm3, ymm4, 0x09  # [max45, min45, min67, max67]

    # Round B: (0,2)↑ (1,3)↑ | (4,6)↓ (5,7)↓
    vpermpd   ymm2, ymm0, 0xB1  # ymm2 = [e2,e3,e0,e1]
    vpminsq   ymm3, ymm0, ymm2
    vpmaxsq   ymm2, ymm0, ymm2
    vblendmpd ymm0, ymm3, ymm2, 0x0C  # [min02, min13, max02, max13]

    vpermpd   ymm4, ymm1, 0xB1  # ymm4 = [e6,e7,e4,e5]
    vpminsq   ymm3, ymm1, ymm4
    vpmaxsq   ymm4, ymm1, ymm4
    vblendmpd ymm1, ymm3, ymm4, 0x03  # [max46, max57, min46, min57]

    # Round C: (0,1)↑ (2,3)↑ | (4,5)↓ (6,7)↓
    vpermpd   ymm2, ymm0, 0x4E
    vpminsq   ymm3, ymm0, ymm2
    vpmaxsq   ymm2, ymm0, ymm2
    vblendmpd ymm0, ymm3, ymm2, 0x05  # [min, max, min, max] → sorted asc

    vpermpd   ymm4, ymm1, 0x4E
    vpminsq   ymm3, ymm1, ymm4
    vpmaxsq   ymm4, ymm1, ymm4
    vblendmpd ymm1, ymm3, ymm4, 0x0A  # [max, min, max, min] → sorted desc

    # === Phase 2: Bitonic merge ===
    # ymm0 is sorted ascending, ymm1 is sorted descending.
    # The concatenation is a bitonic sequence; merge it.

    # Step D: butterfly compare (0,4)↑ (1,5)↑ (2,6)↑ (3,7)↑
    vpminsq   ymm2, ymm0, ymm1
    vpmaxsq   ymm1, ymm0, ymm1
    vmovdqa   ymm0, ymm2

    # Step E: (0,2)↑ (1,3)↑ | (4,6)↑ (5,7)↑
    vpermpd   ymm2, ymm0, 0xB1
    vpminsq   ymm3, ymm0, ymm2
    vpmaxsq   ymm2, ymm0, ymm2
    vblendmpd ymm0, ymm3, ymm2, 0x0C

    vpermpd   ymm4, ymm1, 0xB1
    vpminsq   ymm3, ymm1, ymm4
    vpmaxsq   ymm4, ymm1, ymm4
    vblendmpd ymm1, ymm3, ymm4, 0x0C

    # Step F: (0,1)↑ (2,3)↑ | (4,5)↑ (6,7)↑
    vpermpd   ymm2, ymm0, 0x4E
    vpminsq   ymm3, ymm0, ymm2
    vpmaxsq   ymm2, ymm0, ymm2
    vblendmpd ymm0, ymm3, ymm2, 0x05

    vpermpd   ymm4, ymm1, 0x4E
    vpminsq   ymm3, ymm1, ymm4
    vpmaxsq   ymm4, ymm1, ymm4
    vblendmpd ymm1, ymm3, ymm4, 0x05

    # Store sorted results back
    vmovdqu [r10],    ymm0
    vmovdqu [r10+32], ymm1

    add     r10, 64
    dec     rcx
    jnz     .loop

    vzeroupper
    ret
    .size sort8, .-sort8
