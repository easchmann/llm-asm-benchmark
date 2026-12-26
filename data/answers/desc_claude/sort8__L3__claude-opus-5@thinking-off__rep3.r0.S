/* sort8.S  --  sort each consecutive group of 8 longs ascending, in place.
 *
 * void sort8(long n, long *a);
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Uses Batcher's odd-even merge sorting network for 8 inputs
 * (19 comparators in 6 layers), vectorized with AVX2.
 *
 * Data is held as:
 *   ymm0 = L = [a0,a1,a2,a3]   (lane i = element i)
 *   ymm1 = H = [a4,a5,a6,a7]   (lane i = element 4+i)
 *
 * Signed 64-bit min/max are synthesized from vpcmpgtq + vblendvpd
 * (AVX-512's vpminsq/vpmaxsq are not allowed here).
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* ---- helper macros -------------------------------------------------- */

/* MINMAX a, b, mn, mx, tmpmask
 * signed 64-bit elementwise:  mn = min(a,b), mx = max(a,b)
 * a and b are preserved unless they alias mn/mx.
 * tmpmask is clobbered.  mn and mx must be distinct registers.
 */
.macro  MINMAX  ra, rb, rmn, rmx, rk
        vpcmpgtq        \ra, \rb, \rk           /* rk = (rb > ra) ? -1 : 0 */
        vblendvpd       \rk, \ra, \rb, \rmn     /* mn: rk? a : b  = min   */
        vblendvpd       \rk, \rb, \ra, \rmx     /* mx: rk? b : a  = max   */
.endm

/* PAIRSWAP x, t, k, blendimm
 * Generic in-register comparator layer:
 *   t = permuted copy of x (supplied by caller via the chosen permute),
 * handled inline below instead; macro kept minimal.
 */

/* COMP_PERM x, permop, permimm, bimm, t, u, v, k
 * One intra-register comparator layer:
 *   t = perm(x)
 *   u = min(x,t), v = max(x,t)
 *   x = blend(u, v, bimm)        (bimm bit set -> take v = max)
 */
.macro  COMP_PERM  rx, permimm, bimm, rt, ru, rv, rk
        vpermpd         $\permimm, \rx, \rt
        MINMAX          \rx, \rt, \ru, \rv, \rk
        vblendpd        $\bimm, \rv, \ru, \rx
.endm

/* ---- function ------------------------------------------------------- */

sort8:
        testq   %rdi, %rdi
        jle     .Ldone

        shlq    $3, %rdi                /* rdi = n * 8  = byte length      */
        addq    %rsi, %rdi              /* rdi = end pointer               */

        .p2align 4
.Lloop:
        vmovupd (%rsi), %ymm0           /* L = a0..a3 */
        vmovupd 32(%rsi), %ymm1         /* H = a4..a7 */

/* ---- Layer 1: (0,1) (2,3) (4,5) (6,7) ------------------------------- *
 * Swap the two elements inside each 128-bit lane: vpermpd imm [1,0,3,2]
 *   imm = (2<<6)|(3<<4)|(0<<2)|1 = 0b10_11_00_01 = 0xB1
 * Keep min in even lanes, max in odd lanes -> blend mask 0b1010 = 0xA.
 */
        COMP_PERM       %ymm0, 0xB1, 0xA, %ymm2, %ymm3, %ymm4, %ymm5
        COMP_PERM       %ymm1, 0xB1, 0xA, %ymm2, %ymm3, %ymm4, %ymm5

/* ---- Layer 2: (0,2) (1,3) (4,6) (5,7) ------------------------------- *
 * Swap 128-bit halves: vpermpd imm [2,3,0,1]
 *   imm = (1<<6)|(0<<4)|(3<<2)|2 = 0b01_00_11_10 = 0x4E
 * min in low half, max in high half -> blend mask 0b1100 = 0xC.
 */
        COMP_PERM       %ymm0, 0x4E, 0xC, %ymm2, %ymm3, %ymm4, %ymm5
        COMP_PERM       %ymm1, 0x4E, 0xC, %ymm2, %ymm3, %ymm4, %ymm5

/* ---- Layer 3: (1,2) (5,6) ------------------------------------------- *
 * Swap lanes 1 and 2: vpermpd imm [0,2,1,3]
 *   imm = (3<<6)|(1<<4)|(2<<2)|0 = 0b11_01_10_00 = 0xD8
 * Lane1 gets min, lane2 gets max -> blend mask 0b0100 = 0x4.
 */
        COMP_PERM       %ymm0, 0xD8, 0x4, %ymm2, %ymm3, %ymm4, %ymm5
        COMP_PERM       %ymm1, 0xD8, 0x4, %ymm2, %ymm3, %ymm4, %ymm5

/* ---- Layer 4: (0,4) (1,5) (2,6) (3,7) ------------------------------- *
 * Straight L-vs-H comparator on every lane.
 */
        MINMAX          %ymm0, %ymm1, %ymm3, %ymm4, %ymm5
        vmovapd         %ymm3, %ymm0
        vmovapd         %ymm4, %ymm1

/* ---- Layer 5: (2,4) (3,5) ------------------------------------------- *
 * Elements 2,3 live in L's high half; elements 4,5 in H's low half.
 * A = [L2,L3,H0,H1] via vperm2f128(L,H,0x21); the comparator is then a
 * half-swap comparator inside A (same shape as Layer 2).  Afterwards
 * A = [min2,min3,max4,max5]; put the low half back into L's high half
 * and the high half back into H's low half.
 */
        vperm2f128      $0x21, %ymm1, %ymm0, %ymm2      /* ymm2 = [L2,L3,H0,H1] */
        COMP_PERM       %ymm2, 0x4E, 0xC, %ymm3, %ymm4, %ymm6, %ymm5
        /* L = [L0,L1, A0,A1] : take high half from A's low half */
        vperm2f128      $0x20, %ymm2, %ymm0, %ymm0      /* [L0,L1, A0,A1] */
        /* H = [A2,A3, H2,H3] : take low half from A's high half */
        vperm2f128      $0x31, %ymm1, %ymm2, %ymm1      /* [A2,A3, H2,H3] */

/* ---- Layer 6: (1,2) (3,4) (5,6) ------------------------------------- *
 * First the cross comparator (3,4): L lane3 vs H lane0.
 * Form B = [H0,x,L3,x] cheaply: use the 0x21 trick again.
 *   C = vperm2f128(L,H,0x21) = [L2,L3,H0,H1]
 * We need to compare C lane1 (L3) with C lane2 (H0): that is exactly the
 * Layer 3 pattern (lanes 1<->2) inside C.  Then lane1 = min -> back to
 * L lane3, lane2 = max -> back to H lane0.
 */
        vperm2f128      $0x21, %ymm1, %ymm0, %ymm2      /* [L2,L3,H0,H1] */
        COMP_PERM       %ymm2, 0xD8, 0x4, %ymm3, %ymm4, %ymm6, %ymm5
        vperm2f128      $0x20, %ymm2, %ymm0, %ymm0      /* L = [L0,L1,C0,C1] */
        vperm2f128      $0x31, %ymm1, %ymm2, %ymm1      /* H = [C2,C3,H2,H3] */

/* Then the intra-register comparators (1,2) in L and (5,6) in H. */
        COMP_PERM       %ymm0, 0xD8, 0x4, %ymm2, %ymm3, %ymm4, %ymm5
        COMP_PERM       %ymm1, 0xD8, 0x4, %ymm2, %ymm3, %ymm4, %ymm5

/* ---- store and advance --------------------------------------------- */
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)

        addq    $64, %rsi
        cmpq    %rdi, %rsi
        jb      .Lloop

        vzeroupper
.Ldone:
        ret

        .size   sort8, .-sort8
        .section        .note.GNU-stack,"",@progbits
