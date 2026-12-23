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

    # Sorting network for 8 elements using AVX2
    # We'll use the optimal 19-comparator network:
    # (0,1),(2,3),(4,5),(6,7)
    # (0,2),(1,3),(4,6),(5,7)
    # (0,1),(2,3),(4,5),(6,7)
    # (0,4),(1,5),(2,6),(3,7)
    # (0,1),(2,3),(4,5),(6,7)
    # (0,2),(1,3),(4,6),(5,7)
    # (0,1),(2,3),(4,5),(6,7)

    # Strategy: use vpermq and vpblendd with min/max for each comparison layer

    # Layer 1: (0,1),(2,3),(4,5),(6,7)
    # Shuffle to get pairs in order for min/max
    vpshufd $0xB1, %ymm0, %ymm1    # ymm1 = [1,0,3,2,5,4,7,6] (swap adjacent 64-bit)
    vpminsq %ymm1, %ymm0, %ymm2    # min of each pair
    vpmaxsq %ymm1, %ymm0, %ymm3    # max of each pair
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0  # blend: even positions from min, odd from max

    # Layer 2: (0,2),(1,3),(4,6),(5,7)
    # Swap pairs within each 128-bit half
    vpermq $0xD8, %ymm0, %ymm1     # ymm1 = [0,1,2,3,4,5,6,7] with pairs swapped: [2,3,0,1,6,7,4,5]
    vpermq $0x4E, %ymm0, %ymm2     # ymm2 = [4,5,6,7,0,1,2,3] (swap halves)
    vpermq $0x4E, %ymm1, %ymm3     # ymm3 = [6,7,4,5,2,3,0,1]
    # For (0,2) and (1,3): ymm0[0] vs ymm1[0], ymm0[1] vs ymm1[1], etc.
    vpminsq %ymm1, %ymm0, %ymm4    # min for positions 0,1,4,5
    vpmaxsq %ymm1, %ymm0, %ymm5    # max for positions 0,1,4,5
    vpminsq %ymm3, %ymm2, %ymm6    # min for positions 2,3,6,7
    vpmaxsq %ymm3, %ymm2, %ymm7    # max for positions 2,3,6,7
    # Now blend: positions 0,1 from min/max of layer, positions 2,3 from swapped
    vpblendd $0x33, %ymm4, %ymm6, %ymm8   # low 64 bits of each 128: take 0,2 from min
    vpblendd $0xCC, %ymm5, %ymm7, %ymm9   # high 64 bits: take 1,3 from max
    vpblendd $0xF0, %ymm8, %ymm9, %ymm0   # combine properly

    # Layer 3: (0,1),(2,3),(4,5),(6,7)
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # Layer 4: (0,4),(1,5),(2,6),(3,7) - cross the 128-bit halves
    vpermq $0x4E, %ymm0, %ymm1     # ymm1 = [4,5,6,7,0,1,2,3]
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    # For cross comparison, we need to blend: take low half from min, high half from max
    vpblendd $0xF0, %ymm2, %ymm3, %ymm0

    # Layer 5: (0,1),(2,3),(4,5),(6,7)
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # Layer 6: (0,2),(1,3),(4,6),(5,7)
    vpermq $0xD8, %ymm0, %ymm1     # swap pairs within halves
    vpermq $0x4E, %ymm0, %ymm2
    vpermq $0x4E, %ymm1, %ymm3
    vpminsq %ymm1, %ymm0, %ymm4
    vpmaxsq %ymm1, %ymm0, %ymm5
    vpminsq %ymm3, %ymm2, %ymm6
    vpmaxsq %ymm3, %ymm2, %ymm7
    vpblendd $0x33, %ymm4, %ymm6, %ymm8
    vpblendd $0xCC, %ymm5, %ymm7, %ymm9
    vpblendd $0xF0, %ymm8, %ymm9, %ymm0

    # Layer 7: (0,1),(2,3),(4,5),(6,7)
    vpshufd $0xB1, %ymm0, %ymm1
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vpblendd $0xAA, %ymm2, %ymm3, %ymm0

    # Store result
    vmovdqu %ymm0, (%rsi,%rcx,8)

    add $8, %rcx
    jmp .Lblock_loop

.Ldone:
    ret
    .size sort8, .-sort8
