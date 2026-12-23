.global sort8
.type sort8, @function

.text
.align 16

sort8:
    # Arguments: RDI = n (number of elements), RSI = a (pointer to array)
    # n is multiple of 8
    
    testq %rdi, %rdi
    jz .Lend

    movq %rdi, %rcx        # rcx = n
    shrq $3, %rcx          # rcx = n/8 (number of groups)
    testq %rcx, %rcx
    jz .Lend

    xorl %eax, %eax        # group index = 0

.Lgroup_loop:
    # Load 8 elements (64 bytes) from memory
    vmovdqu (%rsi,%rax,8), %ymm0

    # Sort using sorting network with 19 compare-exchange stages
    
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2      # swap pairs: [1,0,3,2,5,4,7,6]
    vminpd %ymm2, %ymm0, %ymm3      # min of each pair
    vmaxpd %ymm2, %ymm0, %ymm4      # max of each pair
    vblendpd $0x55, %ymm4, %ymm3, %ymm0  # [min,max,min,max,min,max,min,max]

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm0, %ymm2      # [2,3,0,1,6,7,4,5]
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm0  # blend pairs

    # Stage 3: (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2      # [3,2,1,0,7,6,5,4]
    vpermilpd $0x55, %ymm2, %ymm2   # swap within pairs: [2,3,0,1,6,7,4,5]
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0  # [0,min,max,1,4,min,max,5]

    # Stage 4: (0,4), (1,5), (2,6), (3,7)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2  # swap 128-bit lanes
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x0f, %ymm4, %ymm3, %ymm0  # low 4 from min, high 4 from max

    # Stage 5: (0,2), (1,3), (4,6), (5,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0x4e, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x33, %ymm4, %ymm3, %ymm0

    # Stage 6: (1,2), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0

    # Stage 7: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0

    # Stage 8: (2,4), (3,5)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vpermq $0xb1, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xcc, %ymm4, %ymm3, %ymm0

    # Stage 9: (1,2), (3,4), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0

    # Stage 10: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0

    # Stage 11: (2,4), (3,5)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vpermq $0xb1, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xcc, %ymm4, %ymm3, %ymm0

    # Stage 12: (1,2), (3,4), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0

    # Stage 13: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0

    # Stage 14: (2,4)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq $0xb1, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xc0, %ymm4, %ymm3, %ymm0

    # Stage 15: (1,2), (3,4), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0

    # Stage 16: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0

    # Stage 17: (2,4)
    vmovdqa %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vpermq $0xb1, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xc0, %ymm4, %ymm3, %ymm0

    # Stage 18: (1,2), (3,4), (5,6)
    vmovdqa %ymm0, %ymm1
    vpermq $0x93, %ymm0, %ymm2
    vpermilpd $0x55, %ymm2, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0xaa, %ymm4, %ymm3, %ymm0

    # Stage 19: (0,1), (2,3), (4,5), (6,7)
    vmovdqa %ymm0, %ymm1
    vpermq $0xb1, %ymm0, %ymm2
    vminpd %ymm2, %ymm0, %ymm3
    vmaxpd %ymm2, %ymm0, %ymm4
    vblendpd $0x55, %ymm4, %ymm3, %ymm0

    # Store sorted result
    vmovdqu %ymm0, (%rsi,%rax,8)

    # Next group
    addq $8, %rax
    cmpq %rcx, %rax
    jl .Lgroup_loop

.Lend:
    vzeroupper
    ret

.size sort8, .-sort8
