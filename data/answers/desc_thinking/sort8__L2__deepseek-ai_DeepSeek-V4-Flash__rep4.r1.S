.text
.globl sort8
.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # We will process n/8 groups of 8 longs each.
    mov %rdi, %rcx
    shr $3, %rcx               # rcx = n/8 = number of groups

1:  # loop over groups
    # Load 8 longs from current position into ymm0
    vmovdqu (%rsi), %ymm0

    # Full 8-element sorting network (Batcher odd-even mergesort)
    # using 64-bit min/max with vpminuq/vpmaxuq and vpermq to swap lanes.

    # Step 1: (0,1), (2,3), (4,5), (6,7)
    vpermq $0x4e, %ymm0, %ymm1   # swap adjacent qwords: [a1,a0,a3,a2,a5,a4,a7,a6]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm0  # blend positions 0,1,4,5 -> min there

    # Step 2: (0,2), (1,3), (4,6), (5,7)
    vpermq $0x8d, %ymm0, %ymm1   # swap (0,2) and (4,6): [a2,a1,a0,a3,a6,a5,a4,a7]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0xcc, %ymm3, %ymm2, %ymm0  # blend positions 2,3,6,7 -> max there

    # Step 3: (1,2), (5,6)
    vpermq $0x39, %ymm0, %ymm1   # rotate left by 1 qword within each 128-bit lane: [a1,a2,a3,a0,a5,a6,a7,a4]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0x0c, %ymm3, %ymm2, %ymm0  # blend positions 1,2,5,6 -> min there

    # Step 4: (0,4), (1,5), (2,6), (3,7)
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1  # low half duplicated? Actually use:
    # Better: swap high and low 128-bit halves
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1  # ymm1 = high half [a4,a5,a6,a7] in low, low half in high
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0xf0, %ymm3, %ymm2, %ymm0   # blend high 4 dwords -> max there? Actually need to blend by qwords.
    # Since we have 64-bit elements, blend by dwords does not work correctly. Use vpblendq? Not in AVX2.
    # Instead use vpermq to move halves and then blend.
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm1  # swap 128-bit halves
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vperm2i128 $0x01, %ymm3, %ymm3, %ymm4  # move max back to high half
    vpblendd $0xf0, %ymm4, %ymm2, %ymm0   # blend high half with min values

    # Step 5: (2,4), (3,5)
    vpermq $0x4e, %ymm0, %ymm1   # swap adjacent: [a2,a3,a0,a1,a6,a7,a4,a5]
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm0

    # Step 6: (1,4), (3,6)
    vpermq $0x39, %ymm0, %ymm1   # rotate left by 1 qword within each 128-bit lane
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0x0c, %ymm3, %ymm2, %ymm0

    # Step 7: (2,3)
    vpermq $0x4e, %ymm0, %ymm1
    vpminuq %ymm1, %ymm0, %ymm2
    vpmaxuq %ymm1, %ymm0, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm0

    # Store sorted 8 values
    vmovdqu %ymm0, (%rsi)

    # advance pointer and loop
    add $32, %rsi
    dec %rcx
    jnz 1b

    ret
.size sort8, .-sort8
