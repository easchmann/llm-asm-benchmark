/* sort8.S - sort every 8 elements of a long array in place */
    .text
    .globl sort8
    .type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    xor     %eax, %eax              /* i = 0 */
.Lloop:
    cmp     %rdi, %rax              /* while (i < n) */
    jge     .Ldone

    /* load 8 longs (64-bit) from a[i] */
    vmovdqu (%rsi,%rax,8), %ymm0    /* ymm0 = a[i]..a[i+7] */

    /* --- Bitonic sorting network for 8 elements (using XOR trick) --- */
    /* We'll use masked compares with mixes */

    /* Step 1: compare-exchange pairs (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1    /* ymm1 = (1,0,3,2,5,4,7,6) as 32-bit */
    vpcmpgtq %ymm0, %ymm1, %ymm2   /* ymm2 = mask: 1 if ymm1 > ymm0 (per 64-bit) */
    vblendvpd %ymm2, %ymm1, %ymm0, %ymm0 /* low ints become maxima */
    vpblendd %ymm2, %ymm0, %ymm1, %ymm1 /* but we need correctness */

    /* Better method: we'll use actual comparisons with 64-bit lanes.
       We can do this by using vpcmpgtq and then blending with vpblendd (which works on 32-bit lanes).
       Since longs are 64-bit, each pair occupies two 32-bit lanes.
       We'll handle each pair separately for clarity (using masks and shifting). */

    /* Reset: reload original */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* Pairwise sort: compare (0,1), (2,3), (4,5), (6,7) */
    vmovdqa %ymm0, %ymm1
    vpshufd $0x4E, %ymm0, %ymm1    /* swap within each 64-bit: [1,0,3,2,5,4,7,6] as 32-bit */
    vpcmpgtq %ymm0, %ymm1, %ymm2   /* mask: ymm1 > ymm0 elementwise (64-bit) */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3   /* ymm3 = max(a,b) per pair */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4   /* ymm4 = min(a,b) per pair */

    /* Now combine: we need [min0,max0,min1,max1,min2,max2,min3,max3] */
    vpermq $0xD8, %ymm3, %ymm5     /* ymm5 = [max0, max1, max2, max3?] actually not */
    vpermq $0xD8, %ymm4, %ymm6

    /* This is getting complicated. Let's use a simpler approach:
       use 8 individual compares with vpblendd using masks. */

    /* We'll do a full bitonic sorting network with SHUFFLE + COMPARE + BLEND */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* Step 1: compare (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1    /* 1,0,3,2,5,4,7,6 (64-bit lanes swapped) */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3 /* max in pairs */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4 /* min in pairs */
    vpermq $0xD8, %ymm4, %ymm4     /* rearrange to have [min0,min1,min2,min3]? */
    vpermq $0xD8, %ymm3, %ymm3
    /* Actually we want order: min0, min1, min2, min3, max0, max1, max2, max3 */
    vinsertf128 $1, %xmm3, %ymm4, %ymm5 /* [min0..min3, max0..max3] */
    vmovdqa %ymm5, %ymm0

    /* Step 2: compare (0,2), (1,3), (4,6), (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1    /* swap pairs: 2,3,0,1,6,7,4,5 (64-bit) */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vpermq $0xD8, %ymm4, %ymm4
    vpermq $0xD8, %ymm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm4, %ymm0

    /* Step 3: compare (0,1), (2,3), (4,5), (6,7) again */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vpermq $0xD8, %ymm4, %ymm4
    vpermq $0xD8, %ymm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm4, %ymm0

    /* Step 4: compare (0,4), (1,5), (2,6), (3,7) */
    vpermq $0x4E, %ymm0, %ymm1    /* swap halves: 4,5,6,7,0,1,2,3 */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    /* Now merge: we need min in first half, max in second half */
    vpermq $0xD8, %ymm4, %ymm4    /* low half: min0,min1,min2,min3 */
    vpermq $0xD8, %ymm3, %ymm3    /* high half: max0,max1,max2,max3 */
    vinsertf128 $1, %xmm3, %ymm4, %ymm0

    /* Step 5: (0,2) (1,3) (4,6) (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vpermq $0xD8, %ymm4, %ymm4
    vpermq $0xD8, %ymm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm4, %ymm0

    /* Step 6: (0,1) (2,3) (4,5) (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vpermq $0xD8, %ymm4, %ymm4
    vpermq $0xD8, %ymm3, %ymm3
    vinsertf128 $1, %xmm3, %ymm4, %ymm0

    /* store back */
    vmovdqu %ymm0, (%rsi,%rax,8)

    add     $8, %rax
    jmp     .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
