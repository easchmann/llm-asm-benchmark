/*
 *  void sort8(long n, long *a);
 *
 *  Sorts every group of 8 consecutive elements a[8g] .. a[8g+7] in place,
 *  ascending (64-bit signed).  n is a positive multiple of 8.
 *
 *  Per group (k = group index):
 *      ymm0 = a[8k+0..3]   (lane i <-> a[8k+i])
 *      ymm1 = a[8k+4..7]   (lane i <-> a[8k+4+i])
 *
 *  Bitonic sorting network:
 *      (1) sort a[8k+0..3] ascending          (3 comparators)
 *      (2) sort a[8k+4..7] ascending, then reverse the lanes
 *          -> a[8k+4..7] descending           (3 comparators)
 *      (3) bitonic merge, every comparator keeps the smaller value at the
 *          lower index:
 *              distance 4 : (0,4)(1,5)(2,6)(3,7)      (across the two regs)
 *              distance 2 : (0,2)(1,3) and (4,6)(5,7)
 *              distance 1 : (0,1)(2,3) and (4,5)(6,7)
 *
 *  Change with respect to the previous version: the min/max is re-assembled
 *  with VPBLENDVB and a constant byte mask instead of VSHUFPD, whose
 *  immediate operand semantics are error prone.  VPBLENDVB takes the byte
 *  from the *second* source when the corresponding mask byte has its most
 *  significant bit set, so a mask of 0x00 picks the min and 0xFF picks the
 *  max.
 *
 *  CXCHG vec, p, msk
 *      vec : register holding the group of 4 lanes
 *      p   : VPERMQ immediate that copies each lane's partner into that lane
 *      msk : constant mask (0x00 where the lane keeps the smaller value,
 *            0xFF where the lane keeps the larger value)
 */

        .text

        .macro  CXCHG   vec, p, msk
        vpermq      $\p, \vec, %ymm2           /* t = partner value of every lane */
        vpcmpgtq    %ymm2, \vec, %ymm3         /* m = vec > t   (signed)          */
        vpblendvb   %ymm3, %ymm2, \vec, %ymm4  /* min at both lanes               */
        vpblendvb   %ymm3, \vec, %ymm2, %ymm5  /* max at both lanes               */
        vpblendvb   \msk, %ymm5, %ymm4, \vec   /* min at lower, max at upper idx  */
        .endm

        .p2align 4
        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .Ldone
        xorl    %ecx, %ecx

        /* constant lane masks */
        vmovdqu .Lmask_odd(%rip), %ymm6        /* [0,FF,0,FF]  +1 lane 1,3  */
        vmovdqu .Lmask_hi(%rip),  %ymm7        /* [0,0,FF,FF]  +1 lane 2,3  */

.Lloop:
        vmovdqu  (%rsi,%rcx,8), %ymm0
        vmovdqu  32(%rsi,%rcx,8), %ymm1

        /* ---- sort a[8k+0..3] ascending ------------------------------ */
        CXCHG  %ymm0, 0xB1, %ymm6              /* (0,1)(2,3): min at 0,2  */
        CXCHG  %ymm0, 0x4E, %ymm7              /* (0,2)(1,3): min at 0,1  */
        CXCHG  %ymm0, 0xD8, %ymm7              /* (1,2)     : min at 1    */

        /* ---- sort a[8k+4..7] descending ----------------------------- */
        CXCHG  %ymm1, 0xB1, %ymm6
        CXCHG  %ymm1, 0x4E, %ymm7
        CXCHG  %ymm1, 0xD8, %ymm7
        vpermq $0x1B, %ymm1, %ymm1             /* reverse the 4 lanes     */

        /* ---- bitonic merge ------------------------------------------ */

        /* distance 4 : (i,i+4)  ->  min into ymm0, max into ymm1        */
        vpcmpgtq  %ymm1, %ymm0, %ymm3          /* mask = ymm0 > ymm1      */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm4   /* min                    */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm5   /* max                    */
        vmovdqa   %ymm4, %ymm0
        vmovdqa   %ymm5, %ymm1

        /* distance 2 : (0,2)(1,3)  and  (4,6)(5,7)                      */
        CXCHG  %ymm0, 0x4E, %ymm7
        CXCHG  %ymm1, 0x4E, %ymm7

        /* distance 1 : (0,1)(2,3)  and  (4,5)(6,7)                      */
        CXCHG  %ymm0, 0xB1, %ymm6
        CXCHG  %ymm1, 0xB1, %ymm6

        vmovdqu  %ymm0, (%rsi,%rcx,8)
        vmovdqu  %ymm1, 32(%rsi,%rcx,8)

        addq    $8, %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .rodata
        .align 32
/*  keep the smaller value in lanes 0 and 2, the larger one in lanes 1 and 3 */
.Lmask_odd:
        .quad   0, -1, 0, -1
/*  keep the smaller value in lanes 0 and 1, the larger one in lanes 2 and 3 */
.Lmask_hi:
        .quad   0, 0, -1, -1

        .section .note.GNU-stack,"",@progbits
