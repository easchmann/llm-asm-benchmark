.globl sort8
.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # n is a positive multiple of 8

    xor %rcx, %rcx               # index i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    # Load 8 longs from a[rcx*8] into ymm0
    vmovdqu (%rsi,%rcx,8), %ymm0

    # --- Sorting network for 8 elements ---
    # Use a known optimal network:
    # Compare-exchange pairs (indices):
    # 0-1, 2-3, 4-5, 6-7
    # 0-2, 1-3, 4-6, 5-7
    # 0-4, 1-5, 2-6, 3-7
    # 1-2, 3-4, 5-6
    # 1-4, 3-6
    # 2-5, 4-7
    # 2-3, 5-6
    # 4-5

    # We'll perform these using shuffle + compare + blend operations.

    # Step 1: Compare 0-1, 2-3, 4-5, 6-7
    # Shuffle to put pairs adjacent: [0,1,2,3,4,5,6,7] -> pairs in lanes
    # We need to compare each qword with its neighbor.
    vmovdqa %ymm0, %ymm1
    vpermq $0xB1, %ymm0, %ymm1   # swap adjacent 128-bit lanes -> [1,0,3,2,5,4,7,6]
    vpcmpgtq %ymm0, %ymm1, %ymm2 # mask where ymm1 > ymm0 (qword-wise)
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0  # min -> ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1  # max -> ymm1
    vpermq $0xB1, %ymm1, %ymm1   # swap back -> [min0,max0,min2,max2,min4,max4,min6,max6]
    vmovdqa %ymm1, %ymm0         # now ymm0 = [min0,max0,min2,max2,min4,max4,min6,max6]

    # Step 2: Compare 0-2, 1-3, 4-6, 5-7
    # Shuffle to get [2,3,0,1,6,7,4,5]
    vmovdqa %ymm0, %ymm1
    vpermq $0x4E, %ymm0, %ymm1   # [2,3,0,1,6,7,4,5]
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x4E, %ymm1, %ymm1   # back to original ordering
    vmovdqa %ymm1, %ymm0

    # Step 3: Compare 0-4, 1-5, 2-6, 3-7
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm0, %ymm1   # left rotate by 4 positions -> [4,5,6,7,0,1,2,3]
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x93, %ymm1, %ymm1   # right rotate by 4 positions -> back
    vmovdqa %ymm1, %ymm0

    # Step 4: Compare 1-2, 3-4, 5-6
    # Need to compare elements at positions 1&2, 3&4, 5&6
    # Shuffle to get [0,2,1,3,4,6,5,7] for comparison
    vmovdqa %ymm0, %ymm1
    vpermq $0x6C, %ymm0, %ymm1   # [0,2,1,3,4,6,5,7] (swaps pairs 1-2, 3-4, 5-6)
    vpcmpgtq %ymm0, %ymm1, %ymm2 # compare ymm0 vs ymm1 -> find where ymm1 > ymm0
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x6C, %ymm1, %ymm1   # swap back
    vmovdqa %ymm1, %ymm0

    # Step 5: Compare 1-4, 3-6
    # Shuffle to get [0,4,2,6,1,5,3,7] for comparisons
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm0, %ymm1   # rotate left 4 -> [4,5,6,7,0,1,2,3]
    vpermq $0x4E, %ymm1, %ymm1   # [6,7,4,5,2,3,0,1]  (not right, let's do differently)
    # Actually simpler: shuffle to get [0,4,2,6,1,5,3,7]
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm0, %ymm1   # [4,5,6,7,0,1,2,3]
    vpermq $0x8D, %ymm1, %ymm1   # [6,4,7,5,2,0,3,1]  (messy - use explicit approach)

    # To keep it simple and correct, use explicit shuffles:
    # For 1-4: shuffle to put 1 and 4 in same 128-bit lane
    # Instead, let's use a more direct method with vpermq indices.

    # Reset ymm0 to sorted state from step 4
    # We'll use a completely different approach: bitonic sort which is easier to implement correctly.

    # --- Bitonic sort for 8 elements (all ascending) ---
    # Load ymm0
    vmovdqu (%rsi,%rcx,8), %ymm0

    # Step 1: Sort each pair (0-1, 2-3, 4-5, 6-7) ascending
    vmovdqa %ymm0, %ymm1
    vpermq $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0xB1, %ymm1, %ymm1
    vmovdqa %ymm1, %ymm0

    # Step 2: Sort each group of 4 (0-3 ascending, 4-7 ascending)
    # First sort pairs into ascending order for bitonic merge
    # Compare 0-2, 1-3 (both ascending groups)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4E, %ymm0, %ymm1   # [2,3,0,1,6,7,4,5]
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x4E, %ymm1, %ymm1
    vmovdqa %ymm1, %ymm0

    # Now compare 0-1, 2-3, 4-5, 6-7 again (to complete group of 4 sorting)
    vmovdqa %ymm0, %ymm1
    vpermq $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0xB1, %ymm1, %ymm1
    vmovdqa %ymm1, %ymm0

    # Step 3: Merge two sorted groups of 4 into a sorted group of 8
    # Compare 0-4, 1-5, 2-6, 3-7 (ascending)
    vmovdqa %ymm0, %ymm1
    vpermq $0x39, %ymm0, %ymm1   # rotate left 4
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x93, %ymm1, %ymm1   # rotate right 4
    vmovdqa %ymm1, %ymm0

    # Compare 0-2, 1-3, 4-6, 5-7 (internal merge)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0x4E, %ymm1, %ymm1
    vmovdqa %ymm1, %ymm0

    # Compare 0-1, 2-3, 4-5, 6-7 (final)
    vmovdqa %ymm0, %ymm1
    vpermq $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1
    vpermq $0xB1, %ymm1, %ymm1
    vmovdqa %ymm1, %ymm0

    # Store sorted block
    vmovdqu %ymm0, (%rsi,%rcx,8)

    add $8, %rcx
    jmp .Lloop

.Ldone:
    ret
.size sort8, .-sort8
