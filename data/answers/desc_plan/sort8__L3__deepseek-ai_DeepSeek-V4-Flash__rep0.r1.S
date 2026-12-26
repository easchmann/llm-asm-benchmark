    .text
    .globl sort8
    .type sort8, @function

sort8:
    push %rbx
    movq %rdi, %rcx
    shrq $3, %rcx          # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz  .Ldone

    movq %rsi, %rbx        # rbx = current group pointer

.Lloop:
    # Load 8 elements into ymm0 and ymm1
    vmovdqu (%rbx), %ymm0      # elements 0..3
    vmovdqu 32(%rbx), %ymm1    # elements 4..7

    # --- Bitonic sorting network for 8 x 64-bit integers ---
    
    # Stage 1: Sort adjacent pairs within each half
    # Compare (0,1), (2,3), (4,5), (6,7)
    vpcmpgtq %ymm0, %ymm1, %ymm2   # mask = ymm0 > ymm1 (per lane)
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3  # ymm3 = min lanes
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4  # ymm4 = max lanes
    
    # Now ymm3 has [min01, min23, min45, min67]
    #     ymm4 has [max01, max23, max45, max67]
    
    # Stage 2: Sort pairs within each 4-element group
    # Need to exchange elements 0,1 with 2,3 in the low half
    # Extract low 128 bits of ymm3 (elements 0,1) and swap with (2,3)
    vextracti128 $1, %ymm3, %xmm5   # xmm5 = elements 2,3 of ymm3
    vextracti128 $0, %ymm3, %xmm6    # xmm6 = elements 0,1 of ymm3
    vinserti128 $1, %xmm6, %ymm5, %ymm6  # ymm6 = [2,3,0,1] (swapped low half)
    vpcmpgtq %ymm6, %ymm3, %ymm7    # mask = ymm3 > ymm6
    vpblendvb %ymm7, %ymm6, %ymm3, %ymm0  # min of low 4
    vpblendvb %ymm7, %ymm3, %ymm6, %ymm1  # max of low 4
    
    # Now ymm0 = sorted low 4 (elements 0..3), ymm1 = temporary
    # Do the same for high 4 (elements 4..7) from ymm4
    vextracti128 $1, %ymm4, %xmm5   # xmm5 = elements 6,7
    vextracti128 $0, %ymm4, %xmm6    # xmm6 = elements 4,5
    vinserti128 $1, %xmm6, %ymm5, %ymm6  # ymm6 = [6,7,4,5] (swapped high)
    vpcmpgtq %ymm6, %ymm4, %ymm7    # mask = ymm4 > ymm6
    vpblendvb %ymm7, %ymm6, %ymm4, %ymm2  # min of high 4
    vpblendvb %ymm7, %ymm4, %ymm6, %ymm3  # max of high 4
    
    # Now ymm0 = sorted low 4, ymm2 = sorted high 4 (but in wrong order)
    # ymm2 currently has [min45, min67, max45, max67] - need to fix
    
    # Reorder ymm2 to get [min45, min67, max45, max67] → but these are now
    # Actually we need to combine ymm0 and ymm2 for the merge stage
    # Extract the min values from both halves
    vperm2i128 $0x20, %ymm2, %ymm0, %ymm4  # ymm4 = [low of ymm0, low of ymm2] = [0,1,4,5]
    vperm2i128 $0x31, %ymm2, %ymm0, %ymm5  # ymm5 = [high of ymm0, high of ymm2] = [2,3,6,7]
    
    # Now we have the 4 min values in ymm4 and 4 max values in ymm5
    # Stage 3: Merge the two sorted 4-element halves using a bitonic merge
    # Compare corresponding positions: (0,4), (1,5), (2,6), (3,7)
    vpcmpgtq %ymm5, %ymm4, %ymm6    # mask = ymm4 > ymm5
    vpblendvb %ymm6, %ymm5, %ymm4, %ymm0  # ymm0 = min of pairs
    vpblendvb %ymm6, %ymm4, %ymm5, %ymm1  # ymm1 = max of pairs
    
    # Now ymm0 has [min(0,4), min(1,5), min(2,6), min(3,7)]
    #     ymm1 has [max(0,4), max(1,5), max(2,6), max(3,7)]
    
    # Stage 4: Final adjacent swaps to get fully sorted order
    # Swap elements 0↔1 and 2↔3 in ymm0
    vpermq $0x4E, %ymm0, %ymm2      # ymm2 = [1,0,3,2] (swap pairs)
    vpcmpgtq %ymm2, %ymm0, %ymm3    # mask = ymm0 > ymm2
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  # ymm4 = sorted low pair
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5  # ymm5 = sorted high pair
    
    # Also swap elements 4↔5 and 6↔7 in ymm1
    vpermq $0x4E, %ymm1, %ymm2      # ymm2 = [5,4,7,6]
    vpcmpgtq %ymm2, %ymm1, %ymm3    # mask = ymm1 > ymm2
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm6  # ymm6 = sorted low pair
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm7  # ymm7 = sorted high pair
    
    # Now combine:
    # ymm4 = [sorted 0,1], ymm5 = [sorted 2,3]
    # ymm6 = [sorted 4,5], ymm7 = [sorted 6,7]
    
    # But we need to properly interleave these to get final sorted order
    # Final result should be: [min01, min23, min45, min67] in ascending order
    # Store the first 4 elements from ymm4 and ymm5
    vinserti128 $1, %xmm6, %ymm4, %ymm0  # ymm0 = [0,1,4,5] (first half)
    vinserti128 $1, %xmm7, %ymm5, %ymm1  # ymm1 = [2,3,6,7] (second half)
    
    # Store results
    vmovdqu %ymm0, (%rbx)
    vmovdqu %ymm1, 32(%rbx)

    addq $64, %rbx
    decq %rcx
    jnz .Lloop

.Ldone:
    pop %rbx
    ret
    .size sort8, .-sort8
