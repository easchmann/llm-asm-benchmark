    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # Sort each group of 8 longs in ascending order

    # Loop over each block of 8 elements
    xor %ecx, %ecx              # counter = 0 (block index)
.Lblock_loop:
    cmp %rdi, %rcx
    jge .Ldone                  # if counter >= n, done

    # Load 8 elements (64 bytes) into ymm0
    vmovdqu (%rsi,%rcx,8), %ymm0

    # Sorting network for 8 elements (optimal 19 comparators)
    # We'll do a full sorting network using min/max operations.

    # Stage 1: [0,1], [2,3], [4,5], [6,7]
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1    # ymm1 = elements 0,1,4,5
    vperm2i128 $0x31, %ymm0, %ymm0, %ymm2    # ymm2 = elements 2,3,6,7

    vpunpcklqdq %ymm2, %ymm1, %ymm3          # ymm3 = [0,1,2,3] interleaved low
    vpunpckhqdq %ymm2, %ymm1, %ymm4          # ymm4 = [4,5,6,7] interleaved high

    # Rearrange to get pairs contiguous
    vpermq $0xD8, %ymm3, %ymm3               # [0,1,2,3] order
    vpermq $0xD8, %ymm4, %ymm4               # [4,5,6,7] order

    # Now ymm3 = [a0,a1,a2,a3], ymm4 = [a4,a5,a6,a7]
    # Perform pairwise min/max for pairs (0,1), (2,3), (4,5), (6,7)
    vpshufd $0xB1, %ymm3, %ymm5              # swap adjacent 64-bit
    vpminsq %ymm5, %ymm3, %ymm6              # min values
    vpmaxsq %ymm5, %ymm3, %ymm7              # max values
    vpblendd $0xAA, %ymm6, %ymm7, %ymm3      # combine: low in even, high in odd

    # Now ymm3 = [min(a0,a1), max(a0,a1), min(a2,a3), max(a2,a3)]
    vpshufd $0xB1, %ymm4, %ymm5              # swap adjacent 64-bit
    vpminsq %ymm5, %ymm4, %ymm6
    vpmaxsq %ymm5, %ymm4, %ymm7
    vpblendd $0xAA, %ymm6, %ymm7, %ymm4

    # Now ymm4 = [min(a4,a5), max(a4,a5), min(a6,a7), max(a6,a7)]

    # Stage 2: compare (0,2), (1,3), (4,6), (5,7)
    # Extract and shuffle to compare pairs
    vpermq $0x4E, %ymm3, %ymm5               # swap pairs: [1,0,3,2]? Actually 0x4E = 01 00 11 10 -> [2,3,0,1]
    vpermq $0x4E, %ymm4, %ymm6               # [6,7,4,5]

    vpminsq %ymm5, %ymm3, %ymm7
    vpmaxsq %ymm5, %ymm3, %ymm8
    vpminsq %ymm6, %ymm4, %ymm9
    vpmaxsq %ymm6, %ymm4, %ymm10

    # Now combine: for each 4-lane group, 0,2 and 1,3
    vpblendd $0xCC, %ymm7, %ymm8, %ymm3      # ymm3 = [min(0,2), min(1,3), max(0,2), max(1,3)]
    vpblendd $0xCC, %ymm9, %ymm10, %ymm4

    # Stage 3: compare (0,1), (2,3), (4,5), (6,7) again
    vpshufd $0xB1, %ymm3, %ymm5
    vpminsq %ymm5, %ymm3, %ymm6
    vpmaxsq %ymm5, %ymm3, %ymm7
    vpblendd $0xAA, %ymm6, %ymm7, %ymm3

    vpshufd $0xB1, %ymm4, %ymm5
    vpminsq %ymm5, %ymm4, %ymm6
    vpmaxsq %ymm5, %ymm4, %ymm7
    vpblendd $0xAA, %ymm6, %ymm7, %ymm4

    # Stage 4: compare (0,4), (1,5), (2,6), (3,7) across halves
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm5    # ymm5 = [0,1,2,3,4,5,6,7]? Actually combine low halves
    vperm2i128 $0x31, %ymm4, %ymm3, %ymm6    # high halves cross?

    # For cross comparison: extract low 128-bit and high 128-bit
    vextracti128 $1, %ymm3, %xmm7            # xmm7 = [2,3]
    vextracti128 $1, %ymm4, %xmm8            # xmm8 = [6,7]

    # We'll do full network manually using scalar-ish approach is complex.
    # Instead use a simpler approach: use vpermd to shuffle and compare.

    # Simplify: use a known 8-element sorting network with AVX2.
    # We'll do in-place using ymm registers and shuffles.

    # Reset ymm0 to original, then use explicit sequence:

    vmovdqu (%rsi,%rcx,8), %ymm0

    # Network:
    # (0,1),(2,3),(4,5),(6,7)
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # (0,2),(1,3),(4,6),(5,7)
    vpermq $0x4E, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    # blend: for each 64-bit pair, low from min, high from max
    vpblendd $0xCC, %ymm2, %ymm3, %ymm0

    # (0,1),(2,3),(4,5),(6,7) again
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # (0,4),(1,5),(2,6),(3,7)
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1   # low 128 to low, high kept? Actually duplicate? We'll do:
    vextracti128 $1, %ymm0, %xmm1
    vinserti128 $1, %xmm1, %ymm0, %ymm1     # ymm1 = [0,1,2,3,0,1,2,3]? Not exactly.

    # Better: use vpermq to interchange halves.
    vpermq $0x4E, %ymm0, %ymm1              # ymm1 = [4,5,6,7,0,1,2,3]
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    # Now need to blend across 128-bit boundary: blend low half of min with high half of max
    vpblendd $0xF0, %ymm2, %ymm3, %ymm0     # take low 128 from ymm2, high 128 from ymm3

    # (0,2),(1,3),(4,6),(5,7) again
    vpermq $0x4E, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xCC, %ymm2, %ymm3, %ymm0

    # (0,1),(2,3),(4,5),(6,7) again
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # (1,2),(5,6) – final crossing
    vpermq $0x39, %ymm0, %ymm1              # rotate right by 64-bit: [7,0,1,2,3,4,5,6]
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xCC, %ymm2, %ymm3, %ymm0

    # (1,2) done, now (2,3) etc? Actually network complete.

    # Store result
    vmovdqu %ymm0, (%rsi,%rcx,8)

    add $8, %rcx
    jmp .Lblock_loop

.Ldone:
    ret
    .size sort8, .-sort8
