    .text
    .globl sort8
    .type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    xor     %rax, %rax              /* i = 0 */
.Lloop:
    cmp     %rdi, %rax
    jge     .Ldone

    /* Load 8 longs (64-bit) into ymm0 */
    vmovdqu (%rsi,%rax,8), %ymm0

    /* Sort 8 64-bit integers using bitonic network
       This is a standard sorting network for 8 elements:
       Step 1: (0,1), (2,3), (4,5), (6,7)
       Step 2: (0,2), (1,3), (4,6), (5,7)
       Step 3: (0,1), (2,3), (4,5), (6,7)
       Step 4: (0,4), (1,5), (2,6), (3,7)
       Step 5: (0,2), (1,3), (4,6), (5,7)
       Step 6: (0,1), (2,3), (4,5), (6,7)
    */

    /* Step 1: compare-exchange (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1    /* swap adjacent 32-bit halves in each 64-bit: [1,0,3,2,5,4,7,6] */
    vpcmpgtq %ymm0, %ymm1, %ymm2   /* ymm2[i] = 1 if ymm0[i] < ymm1[i] (need to swap) */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3   /* ymm3 = max(a,b) */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4   /* ymm4 = min(a,b) */
    /* Now ymm3 = [a1,a0,a3,a2,a5,a4,a7,a6] where each 64-bit is max */
    /*      ymm4 = [a0,a1,a2,a3,a4,a5,a6,a7] where each 64-bit is min */
    /* Need to rearrange: we want low 128-bit = mins, high 128-bit = maxes */
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0  /* ymm0 = [min0,min1,min2,min3,max0,max1,max2,max3] */

    /* Step 2: compare-exchange (0,2), (1,3), (4,6), (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1    /* swap pairs of 64-bit: [2,3,0,1,6,7,4,5] */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0  /* ymm0 = [min0,min1,min2,min3,max0,max1,max2,max3] */

    /* Step 3: compare-exchange (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0

    /* Step 4: compare-exchange (0,4), (1,5), (2,6), (3,7) */
    vpermq $0x4E, %ymm0, %ymm1     /* swap 128-bit halves: [4,5,6,7,0,1,2,3] */
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0

    /* Step 5: compare-exchange (0,2), (1,3), (4,6), (5,7) */
    vpshufd $0xB1, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0

    /* Step 6: compare-exchange (0,1), (2,3), (4,5), (6,7) */
    vpshufd $0x4E, %ymm0, %ymm1
    vpcmpgtq %ymm0, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0

    /* Store result */
    vmovdqu %ymm0, (%rsi,%rax,8)

    add     $8, %rax
    jmp     .Lloop

.Ldone:
    ret
    .size sort8, .-sort8
