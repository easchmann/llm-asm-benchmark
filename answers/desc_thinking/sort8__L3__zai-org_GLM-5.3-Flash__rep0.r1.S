/* sort8.S - GNU assembler, AT&T syntax, x86-64 System V
 *
 * void sort8(long n, long *a)      rdi = n (positive multiple of 8), rsi = a
 *
 * Sorts every consecutive group of 8 longs into ascending order, in place.
 *
 * Per group of 8 elements (64 bytes):
 *       X = %ymm0 = ( a[0], a[1], a[2], a[3] )
 *       Y = %ymm1 = ( a[4], a[5], a[6], a[7] )
 *
 * Network (bitonic sort):
 *   1. sort X ascending and Y descending:
 *        CE(0,1)(2,3)  asc/desc, CE(0,2)(1,3) asc/desc, CE(1,2) asc/desc
 *   2. bitonic merge: CE(i,i+4) ; CE(0,2)(1,3)(4,6)(5,7) ; CE(0,1)(2,3)(4,5)(6,7)
 *
 * Compare-exchange implementation (no 64-bit integer min/max, no blends):
 * For a register r, let s = permq(r, ISWAP) hold each position's partner,
 * m = (r > s) per qword (vpcmpgtq, destination last in AT&T syntax), and
 * A = permq(r, ISPLIT), B = permq(s, ISPLIT) with A^B = permq(r^s, ISPLIT).
 * Then (all selects built from commutative vpxor/vpand, order-proof):
 *   ascending  output = A ^ (m & (A^B)) = m ? B : A   (min at lower pos)
 *   descending output = B ^ (m & (A^B)) = m ? A : B   (max at lower pos)
 * where at ISPLIT positions A carries r and B carries s at positions that
 * receive the min, and vice versa at positions that receive the max.
 *
 * Permutation immediates (vpermq qword indices):
 *   ISWAP  0xB1: (1,0,3,2)   ISPLIT 0xA0: (0,0,2,2)   pairs (0,1),(2,3)
 *   ISWAP  0x4E: (2,3,0,1)   ISPLIT 0x44: (0,1,0,1)   pairs (0,2),(1,3)
 *   ISWAP  0xD8: (0,2,1,3)   ISPLIT 0xD4: (0,1,1,3)   pair  (1,2)
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

/* CE \r \iswap \isplit \dir : compare-exchange phase within one ymm.
   \dir = 0: ascending (min at lower position), 1: descending. */
.macro CE r, iswap, isplit, dir
        vpermq    $\iswap, \r, %ymm2      /* s = partner of every pos     */
        vpxor     %ymm2, \r, %ymm3        /* x = r ^ s                    */
        vpcmpgtq  %ymm2, \r, %ymm4        /* m = r > s (signed, per qw)   */
        vpermq    $\isplit, %ymm3, %ymm3  /* ab = permq(x) = A ^ B        */
        vpand     %ymm3, %ymm4, %ymm4     /* t = m & (A^B)                */
        vpermq    $\isplit, \r, %ymm5     /* A = permq(r)                 */
        vpermq    $\isplit, %ymm2, %ymm2  /* B = permq(s)                 */
.if \dir
        vpxor     %ymm4, %ymm2, \r        /* out = B ^ t = m ? A : B (desc)*/
.else
        vpxor     %ymm4, %ymm5, \r        /* out = A ^ t = m ? B : A (asc) */
.endif
.endm

sort8:
        mov     %rdi, %rax
        shr     $3, %rax                      /* number of groups = n / 8   */

.p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0                 /* X = a[0..3]                */
        vmovdqu 32(%rsi), %ymm1               /* Y = a[4..7]                */

                                              /* sort X ascending           */
        CE      %ymm0, 0xB1, 0xA0, 0
        CE      %ymm0, 0x4E, 0x44, 0
        CE      %ymm0, 0xD8, 0xD4, 0
                                              /* sort Y descending          */
        CE      %ymm1, 0xB1, 0xA0, 1
        CE      %ymm1, 0x4E, 0x44, 1
        CE      %ymm1, 0xD8, 0xD4, 1
                                              /* X asc, Y desc: bitonic     */

                                              /* merge, distance 4:
                                                 min -> X, max -> Y          */
        vpxor     %ymm1, %ymm0, %ymm2       /* x = X ^ Y                  */
        vpcmpgtq  %ymm1, %ymm0, %ymm3       /* m = X > Y                  */
        vpand     %ymm2, %ymm3, %ymm2       /* t = m & x                  */
        vpxor     %ymm2, %ymm0, %ymm0       /* X = X ^ t = min            */
        vpxor     %ymm2, %ymm1, %ymm1       /* Y = Y ^ t = max            */

        CE      %ymm0, 0x4E, 0x44, 0         /* merge distance 2           */
        CE      %ymm1, 0x4E, 0x44, 0

        CE      %ymm0, 0xB1, 0xA0, 0         /* merge distance 1           */
        CE      %ymm1, 0xB1, 0xA0, 0

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

        add     $64, %rsi
        dec     %rax
        jnz     .Lloop
        ret

        .size   sort8, .-sort8
