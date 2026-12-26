/*
 * sort8.S — void sort8(long n, long *a)   (GNU as, AT&T, SysV x86-64)
 *
 * Sorts each aligned-ish block of 8 longs in place using the 19-comparator
 * optimal network.  Per block:
 *      ymm0 = LO = positions 0..3      ymm1 = HI = positions 4..7
 *      position p <=> qword lane p&3 of LO (p<4) or of HI (p>=4).
 *
 * Compare-exchange (i<j) branchlessly, no blends:
 *      m = predicate(all-ones where swap needed), d = x ^ y,
 *      e = m & d;  x ^= e;  y ^= e.          (e=0 keeps both sides.)
 * For pair (a,b) in one register R with partner permutation P (P[a]=old b,
 * P[b]=old a), the raw compare R > P gives [c ~c ...]; VPERMQ broadcasts it
 * to [c c ...].  For cross pairs the partner lanes are arranged so idle
 * lanes re-compare a SETTLED comparator; its invariant v[i] <= v[j]
 * persists (i only ever receives mins, j only maxes), so their masks are
 * provably 0 — no dummy masking needed.
 *
 * Layers (pairwise-disjoint comparators, exactly NET's order):
 *   L1: (0,1)(2,3) | (4,5)(6,7)        L2: (0,2)(1,3) | (4,6)(5,7)
 *   L3: (1,2) | (5,6)                  L4: (0,4)(1,5)(2,6)(3,7)  [NET 10..13]
 *   L5: (1,4)(3,6)  [NET 14,15]        L6: (2,4)(3,5)  [NET 16,17]
 *   L7: (3,4)       [NET 18]
 */
        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        leaq    (%rsi,%rdi,8), %rax             /* rax = a + 8n (bytes)     */

.Lblock:
        vmovdqu (%rsi), %ymm0                   /* LO = a[g..g+3]           */
        vmovdqu 32(%rsi), %ymm1                 /* HI = a[g+4..g+7]         */

/* ---- L1: (0,1)(2,3) | (4,5)(6,7) :  P=[1 0 3 2], bcast 0xA0 ---------- */
        vpermq    $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3           /* raw=[c01 ~c01 c23 ~c23]  */
        vpermq    $0xA0, %ymm3, %ymm3           /* m  =[c01 c01 c23 c23]    */
        vpxor     %ymm2, %ymm0, %ymm4           /* d = LO ^ P               */
        vpand     %ymm4, %ymm3, %ymm3           /* e = m & d                */
        vpxor     %ymm3, %ymm0, %ymm0           /* LO = min/max             */
        vpermq    $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0xA0, %ymm3, %ymm3
        vpxor     %ymm2, %ymm1, %ymm4
        vpand     %ymm4, %ymm3, %ymm3
        vpxor     %ymm3, %ymm1, %ymm1

/* ---- L2: (0,2)(1,3) | (4,6)(5,7) :  P=[2 3 0 1], bcast 0x44 ---------- */
        vpermq    $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3           /* raw=[c02 c13 ~c02 ~c13]  */
        vpermq    $0x44, %ymm3, %ymm3           /* m  =[c02 c13 c02 c13]    */
        vpxor     %ymm2, %ymm0, %ymm4
        vpand     %ymm4, %ymm3, %ymm3
        vpxor     %ymm3, %ymm0, %ymm0
        vpermq    $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0x44, %ymm3, %ymm3
        vpxor     %ymm2, %ymm1, %ymm4
        vpand     %ymm4, %ymm3, %ymm3
        vpxor     %ymm3, %ymm1, %ymm1

/* ---- L3: (1,2) | (5,6) :  P=[0 2 1 3], bcast 0xD4 --------------------- */
        vpermq    $0xD8, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3           /* raw=[0 c12 ~c12 0]       */
        vpermq    $0xD4, %ymm3, %ymm3           /* m  =[0 c12 c12 0]        */
        vpxor     %ymm2, %ymm0, %ymm4
        vpand     %ymm4, %ymm3, %ymm3
        vpxor     %ymm3, %ymm0, %ymm0
        vpermq    $0xD8, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermq    $0xD4, %ymm3, %ymm3
        vpxor     %ymm2, %ymm1, %ymm4
        vpand     %ymm4, %ymm3, %ymm3
        vpxor     %ymm3, %ymm1, %ymm1

/* ---- L4 (NET 10..13): (0,4)(1,5)(2,6)(3,7), lane-wise LO<->HI -------- */
        vpxor     %ymm1, %ymm0, %ymm3           /* d = LO ^ HI              */
        vpcmpgtq  %ymm1, %ymm0, %ymm4           /* m = LO > HI              */
        vpand     %ymm3, %ymm4, %ymm4           /* e = m & d                */
        vpxor     %ymm4, %ymm0, %ymm0           /* LO = mins                */
        vpxor     %ymm4, %ymm1, %ymm1           /* HI = maxes               */

/* ---- L5: (1,4)(3,6) ----------------------------------------------------
   LO partners [H0 H0 H2 H2]: raw = [0 c14 0 c36] (lanes 0,2 re-check the
   settled (0,4)/(2,6): L<=H -> 0).  HI partners [L1 L1 L3 L3] (from old LO):
   P > HI = [c14 0 c36 0] (idle lanes 1,3 compare L<=H -> 0).              */
        vmovdqa   %ymm0, %ymm2
        vpermq    $0xA0, %ymm1, %ymm3           /* [H0 H0 H2 H2]            */
        vpcmpgtq  %ymm3, %ymm0, %ymm4           /* [0 c14 0 c36]            */
        vpxor     %ymm3, %ymm0, %ymm5
        vpand     %ymm5, %ymm4, %ymm4
        vpxor     %ymm4, %ymm0, %ymm0           /* pos1=pos3 get mins       */
        vpermq    $0xF5, %ymm2, %ymm3           /* [L1 L1 L3 L3]            */
        vpcmpgtq  %ymm1, %ymm3, %ymm5           /* [c14 0 c36 0]            */
        vpxor     %ymm3, %ymm1, %ymm6
        vpand     %ymm6, %ymm5, %ymm5
        vpxor     %ymm5, %ymm1, %ymm1           /* pos4=pos6 get maxes      */

/* ---- L6: (2,4)(3,5) ----------------------------------------------------
   LO partners [F4 F4 F4 h5] (F4 = pos4 value): raw = [0 0 c24 c35].
   HI partners [L2 L3 L3 L3] (from old LO): P > HI = [c24 c35 0 0],
   idle lanes 2,3 hold L3 <= F6/H3 -> 0.                                   */
        vmovdqa   %ymm0, %ymm2
        vpermq    $0x40, %ymm1, %ymm3           /* [F4 F4 F4 h5]            */
        vpcmpgtq  %ymm3, %ymm0, %ymm4           /* [0 0 c24 c35]            */
        vpxor     %ymm3, %ymm0, %ymm5
        vpand     %ymm5, %ymm4, %ymm4
        vpxor     %ymm4, %ymm0, %ymm0           /* pos2=pos3 get mins       */
        vpermq    $0xFE, %ymm2, %ymm3           /* [L2 L3 L3 L3]            */
        vpcmpgtq  %ymm1, %ymm3, %ymm5           /* [c24 c35 0 0]            */
        vpxor     %ymm3, %ymm1, %ymm6
        vpand     %ymm6, %ymm5, %ymm5
        vpxor     %ymm5, %ymm1, %ymm1           /* pos4=pos5 get maxes      */

/* ---- L7: (3,4) ----------------------------------------------------------
   LO partners [G4 G4 F6 G4]: raw = [0 0 0 c34].
   HI partners [G3 F1 G2 G3] (from old LO): P > HI = [c34 0 0 0].          */
        vmovdqa   %ymm0, %ymm2
        vpermq    $0xA0, %ymm1, %ymm3           /* [G4 G4 F6 G4]            */
        vpcmpgtq  %ymm3, %ymm0, %ymm4           /* [0 0 0 c34]              */
        vpxor     %ymm3, %ymm0, %ymm5
        vpand     %ymm5, %ymm4, %ymm4
        vpxor     %ymm4, %ymm0, %ymm0           /* pos3 gets min            */
        vpermq    $0xE7, %ymm2, %ymm3           /* [G3 F1 G2 G3]            */
        vpcmpgtq  %ymm1, %ymm3, %ymm5           /* [c34 0 0 0]              */
        vpxor     %ymm3, %ymm1, %ymm6
        vpand     %ymm6, %ymm5, %ymm5
        vpxor     %ymm5, %ymm1, %ymm1           /* pos4 gets max            */

/* ---- store block and loop --------------------------------------------- */
        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi
        cmpq    %rax, %rsi
        jb      .Lblock
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
