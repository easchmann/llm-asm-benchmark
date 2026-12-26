    .text
    .globl sort8
    .type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    xor     %eax, %eax              /* i = 0 */
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone

    /* Load 8 longs (64-bit) */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* --- Bitonic sorting network for 8 elements --- */
    /* Step 1: compare-exchange pairs (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1    /* swap within each 64-bit: [1,0,3,2,5,4,7,6] */
    vpcmpgtq %ymm0, %ymm1, %ymm2   /* mask: ymm1 > ymm0 for each 64-bit */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3   /* ymm3 = max(a,b) in each pair */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4   /* ymm4 = min(a,b) in each pair */
    /* Now combine: [min0,max0,min1,max1,min2,max2,min3,max3] */
    vpermq $0xD8, %ymm4, %ymm4     /* [min0,min1,min2,min3, ???] */
    vpermq $0xD8, %ymm3, %ymm3     /* [max0,max1,max2,max3, ???] */
    /* Rearrange: we want low half = min0..min3, high half = max0..max3 */
    vpermq $0x8D, %ymm4, %ymm4     /* actually just use vperm2i128 */
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0  /* low = min, high = max */
    
    /* Step 2: compare (0,2), (1,3), (4,6), (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1    /* swap pairs: [2,3,0,1,6,7,4,5] (64-bit) */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0  /* same combine */

    /* Step 3: compare (0,1), (2,3), (4,5), (6,7) again */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0

    /* Step 4: compare (0,4), (1,5), (2,6), (3,7) */
    vpermq $0x4E, %ymm0, %ymm1     /* swap halves: [4,5,6,7,0,1,2,3] */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3   /* max in each pair */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4   /* min in each pair */
    /* Now: low = min(0,4),min(1,5),min(2,6),min(3,7) */
    /* high = max(0,4),max(1,5),max(2,6),max(3,7) */
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0  /* low = min, high = max */

    /* Step 5: (0,2) (1,3) (4,6) (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0

    /* Step 6: (0,1) (2,3) (4,5) (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm3, %ymm4, %ymm0

    /* Store result */
    vmovdqu %ymm0, (%rsi,%rax,8)

    add     $8, %rax
    jmp     .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
