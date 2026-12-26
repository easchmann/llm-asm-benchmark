.text
.globl sort8
.type sort8,@function

sort8:
    # rdi = n (multiple of 8), rsi = pointer to array
    xor %rcx,%rcx               # index = 0
    
.Lloop:
    cmp %rdi,%rcx
    jge .Ldone
    
    # Load 8 elements into ymm0: [a0,a1,a2,a3,a4,a5,a6,a7]
    vmovdqu (%rsi,%rcx,8),%ymm0
    
    # Sorting network for 8 elements (64-bit each)
    # Algorithm: Batcher's bitonic sort / odd-even merge sort
    
    # Step 1: Sort adjacent pairs (0,1), (2,3), (4,5), (6,7)
    # For each pair, compare and swap if needed
    # Use vpermq to create shifted versions for pair comparison
    
    # Create two registers with elements offset by 1 within each 4-element group
    # Pattern: [a1,a0,a3,a2,a5,a4,a7,a6]
    vpermq $0x9c,%ymm0,%ymm1    # 0x9c = 10 01 11 00 -> [1,0,3,2,5,4,7,6]
    
    vpcmpgtq %ymm0,%ymm1,%ymm2   # ymm2 = 1 if ymm1 > ymm0 (element-wise)
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3  # min in ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0  # max in ymm0
    # After step 1: each pair (0,1),(2,3),(4,5),(6,7) is sorted in ymm0
    
    # Step 2: Sort pairs (0,2), (1,3), (4,6), (5,7)
    # Create pattern: [a2,a3,a0,a1,a6,a7,a4,a5]
    vpermq $0xa5,%ymm0,%ymm1    # 0xa5 = 10 10 01 01 -> [2,3,0,1,6,7,4,5]
    
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    # After step 2: ymm0 has sorted 4-element groups: [a0,a1,a2,a3] and [a4,a5,a6,a7] each sorted
    
    # Step 3: Cross the two 4-element groups
    # Compare positions 2,3 with 4,5 (swap if needed)
    # Create pattern: [a4,a5,a6,a7,a0,a1,a2,a3] (swap halves)
    vpermq $0x4e,%ymm0,%ymm1
    
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    # After step 3: We have corrected the middle pairs (2,4) and (3,5)
    
    # Step 4: Final merging - sort (1,4), (2,5), (3,6)
    # Create pattern: swap elements 1<->4, 2<->5, 3<->6
    # Build via permute: [1,2,3,4,5,6,7,0] rotated
    vpermq $0x39,%ymm0,%ymm1    # rotate right by 1: [1,2,3,4,5,6,7,0]
    
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    
    # Step 5: Two more passes to complete the bitonic sort
    # Compare (1,2), (3,4), (5,6)
    vpermq $0x39,%ymm0,%ymm1    # rotate right by 1
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    
    # Compare (0,1), (2,3), (4,5), (6,7) again
    vpermq $0x9c,%ymm0,%ymm1    # [1,0,3,2,5,4,7,6]
    vpcmpgtq %ymm0,%ymm1,%ymm2
    vpblendvb %ymm2,%ymm1,%ymm0,%ymm3
    vpblendvb %ymm2,%ymm0,%ymm1,%ymm0
    
    # Store result
    vmovdqu %ymm0,(%rsi,%rcx,8)
    
    add $8,%rcx
    jmp .Lloop
    
.Ldone:
    ret

.size sort8, .-sort8
