        .text
        .globl  sort8
        .type   sort8, @function

/*
 * void sort8(long n, long *a);
 *
 * Each group of 8 consecutive elements of a[] is sorted ascending in place
 * (n is a positive multiple of 8).
 *
 * One group lives in two 256-bit registers
 *
 *      ymm0 = (a0 a1 a2 a3)   world positions 0..3
 *      ymm1 = (a4 a5 a6 a7)   world positions 4..7
 *
 * and is sorted with Batcher's bitonic network (the low index of a pair
 * receives the minimum in a '+' round, the maximum in a '-' round):
 *
 *   1)  (0,1)+ (2,3)-   (4,5)+ (6,7)-
 *   2)  (0,2)+ (1,3)+   (4,6)- (5,7)-
 *   3)  (0,1)+ (2,3)+   (4,5)- (6,7)-
 *   4)  (0,4)+ (1,5)+   (2,6)+ (3,7)+
 *   5)  (0,2)+ (1,3)+   (4,6)+ (5,7)+
 *   6)  (0,1)+ (2,3)+   (4,5)+ (6,7)+
 *
 * Round 4 compares the same lanes of the two registers (3 instructions
 * for 4 compare-exchanges).  The other rounds compare lanes inside one
 * register.  The two lanes of a pair are compared at once by first
 * mirroring the register with vpermq; only the two involutions
 *
 *      0xB1 = (0,1)(2,3)          0x4E = (0,2)(1,3)
 *
 * are needed.  A "mirrored" round then costs five instructions
 *
 *      y   = vpermq(x)              mirror the lanes
 *      m   = vpcmpgtq (x > y)       mask for both lanes of every pair
 *      lo  = vpblendvb(m, y, x)     min of each pair (at both lanes)
 *      hi  = vpblendvb(m, x, y)     max of each pair (at both lanes)
 *      out = vpblendd(imm8, hi, lo) min/max put at the correct lanes
 *
 * vpblendd's immediate selects 'hi' in the lanes that must receive the
 * maximum of the pair:
 *
 *      0x3C : lanes 1,2     0xF0 : lanes 2,3     0xCC : lanes 1,3
 *      0x0F : lanes 0,1     0x33 : lanes 0,2
 *
 * All data are signed 64 bit (vpcmpgtq is signed), only AVX/AVX2 is used
 * and no other function is called.
 */
sort8:
        test    %rsi, %rsi
        jle     .Lret

        lea     (%rdi,%rsi,8), %rax          /* one past the end */
        .p2align 4

.Lloop:
        vmovdqu  (%rdi),   %ymm0              /* (a0 a1 a2 a3) */
        vmovdqu  32(%rdi), %ymm1              /* (a4 a5 a6 a7) */

        /* ---- round 1: (0,1)+ (2,3)- (4,5)+ (6,7)- ---------------- */
        vpermq   $0xB1, %ymm0, %ymm2          /* (a1 a0 a3 a2) */
        vpcmpgtq %ymm2, %ymm0, %ymm3          /* x > mirrored?   */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* lo */
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5  /* hi */
        vpblendd $0x3C, %ymm5, %ymm4, %ymm0   /* max -> lanes 1,2 */

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0x3C, %ymm5, %ymm4, %ymm1

        /* ---- round 2: (0,2)+ (1,3)+ (4,6)- (5,7)- ---------------- */
        vpermq   $0x4E, %ymm0, %ymm2          /* (a2 a3 a0 a1) */
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm0   /* max -> lanes 2,3 */

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0x0F, %ymm5, %ymm4, %ymm1   /* max -> lanes 0,1 */

        /* ---- round 3: (0,1)+ (2,3)+ (4,5)- (6,7)- ---------------- */
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm0   /* max -> lanes 1,3 */

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0x33, %ymm5, %ymm4, %ymm1   /* max -> lanes 0,2 */

        /* ---- round 4: (0,4)+ (1,5)+ (2,6)+ (3,7)+ ---------------- */
        vpcmpgtq %ymm1, %ymm0, %ymm2          /* lanes of ymm0 > ymm1 */
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm3  /* minima */
        vpblendvb %ymm2, %ymm0, %ymm1, %ymm1  /* maxima */
        vmovdqa  %ymm3, %ymm0

        /* ---- round 5: (0,2)+ (1,3)+ (4,6)+ (5,7)+ ---------------- */
        vpermq   $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm0

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm1

        /* ---- round 6: (0,1)+ (2,3)+ (4,5)+ (6,7)+ ---------------- */
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm0

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm1

        vmovdqu  %ymm0, (%rdi)
        vmovdqu  %ymm1, 32(%rdi)

        add      $64, %rdi
        cmp      %rax, %rdi
        jb       .Lloop

        vzeroupper
.Lret:
        ret

        .size   sort8, .-sort8
