/*
 * void sort8(long n, long *a);
 *
 * System V AMD64 ABI :  n -> %rdi ,  a -> %rsi .
 * Sorts every consecutive block of 8 elements of a[] into ascending order,
 * in place.  n is a positive multiple of 8.
 *
 * Method (block of 8 longs, columns of 4 lanes):
 *
 *     x = [a0 a1 a2 a3]        y = [a4 a5 a6 a7]
 *
 *   1. sort x ascending, sort y descending        -> [x asc][y desc] is bitonic
 *   2. bitonic merge: compare x[i] and y[i], min -> x[i], max -> y[i]
 *   3. both halves are bitonic: sort each one with the 4-item bitonic merge
 *      (0,2) (1,3) (0,1) (2,3)
 *
 * Every compare/exchange is done with vpcmpgtq + vpblendvb.  A lane mask
 * built by vpcmpgtq is 0 or -1 per 64-bit lane; XOR-ing it with one of the
 * three constant lane masks held in ymm5/ymm6/ymm7 selects which of the two
 * compared values goes to which result lane, so no extra blends are needed.
 *
 *   ymm5 = [ 0 -1 -1  0 ]   (Kc: pairs (0,1),(2,3) -> min,max,max,min)
 *   ymm6 = [ 0  0 -1 -1 ]   (Kb: (0,2),(1,3)  -> min,min,max,max)
 *   ymm7 = [ 0 -1  0 -1 ]   (Ka: pairs (0,1),(2,3) -> min,max,min,max)
 *
 *   ymm0 = x (data)   ymm1 = y (data)   ymm2 = permuted copy   ymm3 = mask
 */

        .text
        .p2align 4
        .globl  sort8
        .type   sort8,@function
sort8:
        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- constant lane masks ---- */
        vpcmpeqd  %ymm0, %ymm0, %ymm0          /* ymm0 = all ones  */
        vpxor     %ymm1, %ymm1, %ymm1          /* ymm1 = all zeros */
        vpblendq  $0x6, %ymm0, %ymm1, %ymm5    /* Kc = [ 0,-1,-1, 0] */
        vpblendq  $0xC, %ymm0, %ymm1, %ymm6    /* Kb = [ 0, 0,-1,-1] */
        vpblendq  $0xA, %ymm0, %ymm1, %ymm7    /* Ka = [ 0,-1, 0,-1] */

        .p2align 4
.Lloop:
        vmovdqu   (%rsi), %ymm0                 /* x = a[0..3] */
        vmovdqu   32(%rsi), %ymm1               /* y = a[4..7] */

        /* ============ sort the 4 lanes of x ascending ============ */
        /* phase P: -> [min01, max01, max23, min23]  (bitonic)        */
        vpshufd   $0x4E, %ymm0, %ymm2          /* t = [x1 x0 x3 x2] */
        vpcmpgtq  %ymm2, %ymm0, %ymm3          /* k = (x > t)       */
        vpxor     %ymm5, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        /* phase Q: (0,2) (1,3), min to lower half                    */
        vpermq    $0x4E, %ymm0, %ymm2          /* t = [x2 x3 x0 x1] */
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        /* phase R: (0,1) (2,3)                                       */
        vpshufd   $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0  /* x sorted ascending */

        /* ============ sort y ascending, then reverse (descending) == */
        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm5, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1  /* y sorted ascending */
        vpermq    $0x1B, %ymm1, %ymm1          /* y descending */

        /* ======= bitonic merge: x[i] vs y[i], min->x , max->y ====== */
        vpcmpgtq  %ymm1, %ymm0, %ymm3          /* k = (x > y)        */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm2   /* t = min(x,y)       */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1   /* y = max(x,y)       */
        vmovdqa   %ymm2, %ymm0                 /* x = min(x,y)       */

        /* === both halves are bitonic: sort each (Q then R) ========= */
        /* x */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        vpshufd   $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
        /* y */
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm6, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
        vpshufd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpxor     %ymm7, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

        /* ---- store the sorted block ---- */
        vmovdqu   %ymm0, (%rsi)
        vmovdqu   %ymm1, 32(%rsi)

        addq      $64, %rsi
        subq      $8, %rdi
        jg        .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section    .note.GNU-stack,"",@progbits
