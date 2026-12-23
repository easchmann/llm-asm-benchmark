    .text
    .globl sort8
    .type sort8, @function

sort8:
    push %rbx
    movq %rsi, %rbx        # rbx = base pointer to a
    movq %rdi, %rcx
    shrq $3, %rcx          # rcx = n / 8 (number of groups)
    testq %rcx, %rcx
    jz  .Ldone             # if no groups, return

.Lloop:
    # Load 8 elements: first 4 into ymm0, next 4 into ymm1
    vmovdqu (%rbx), %ymm0
    vmovdqu 32(%rbx), %ymm1

    # --- Sorting network for 8 elements using 64-bit compares ---
    # Step 1: compare (0,1), (2,3), (4,5), (6,7)
    vpcmpgtq %ymm0, %ymm1, %ymm2   # ymm2 = ymm0 > ymm1 ? per 64-bit lane
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm3  # ymm3 = min(ymm0, ymm1) per lane
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm4  # ymm4 = max(ymm0, ymm1) per lane

    # Rearrange: now ymm3 has the smaller values, ymm4 the larger values (positions 0,1,2,3 and 4,5,6,7 respectively)

    # Step 2: compare (0,2) and (1,3) — split within ymm3
    vpermq $0x4E, %ymm3, %ymm0    # ymm0 = [2,3,0,1] (swap pairs)
    vpcmpgtq %ymm0, %ymm3, %ymm5  # ymm5 = ymm3 > ymm0
    vpblendvb %ymm5, %ymm3, %ymm0, %ymm2  # ymm2 = min(ymm3, swapped)
    vpblendvb %ymm5, %ymm0, %ymm3, %ymm1  # ymm1 = max(ymm3, swapped)

    # Step 3: compare (4,6) and (5,7) — split within ymm4
    vpermq $0x4E, %ymm4, %ymm0    # ymm0 = [6,7,4,5]
    vpcmpgtq %ymm0, %ymm4, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm3  # ymm3 = min(ymm4, swapped)
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm1  # ymm1 = max(ymm4, swapped)

    # Step 4: compare (0,4), (1,5), (2,6), (3,7) — merge the two halves
    vperm2i128 $0x20, %ymm1, %ymm2, %ymm0  # ymm0 = [low half of ymm2, low half of ymm1]
    vperm2i128 $0x31, %ymm1, %ymm2, %ymm4  # ymm4 = [high half of ymm2, high half of ymm1]
    # Now ymm0 has lower four elements of the two sorted halves, ymm4 the upper four
    vpcmpgtq %ymm4, %ymm0, %ymm5   # compare lane-wise
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm2  # ymm2 = min per lane
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm1  # ymm1 = max per lane

    # Step 5: final adjacent swaps (0,1), (2,3), (4,5), (6,7)
    vpermq $0x4E, %ymm2, %ymm0     # swapped pairs from ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  # ymm4 = min
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5  # ymm5 = max

    # Now combine: final sorted order is in ymm4 (positions 0,1,2,3) and ymm5 (positions 4,5,6,7)
    # Store back
    vmovdqu %ymm4, (%rbx)
    vmovdqu %ymm5, 32(%rbx)

    addq $64, %rbx
    decq %rcx
    jnz .Lloop

.Ldone:
    pop %rbx
    ret
    .size sort8, .-sort8
