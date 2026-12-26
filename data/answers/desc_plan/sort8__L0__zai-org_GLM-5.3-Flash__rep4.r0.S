# ---------------------------------------------------------------------------
# sort8.S -- sort long[] in place, 8 elements at a time, with the classic
#            19-comparator sorting network, fully vectorized with AVX2.
#
# void sort8(long n, long *a)
#     rdi = n  (positive multiple of 8)
#     rsi = a  (array of n signed 64-bit values, sorted in place)
#
# The array is processed in groups of 8 longs (one 64-byte cache-line
# chunk = two YMM registers):
#     ymm0 = v[0..3]   (lanes 0..3)
#     ymm1 = v[4..7]   (lanes 0..3 <-> v[4..7])
#
# The 19 comparators are grouped in program order into layers of
# pairwise-disjoint comparators; every comparator is executed
# branchlessly as:  m = vpcmpgtq(a,b); min = m ? b : a; max = m ? a : b
# via vpblendvb.  No AVX-512 is used.
#
# NOTE on AT&T syntax for vpblendvb:
#     vpblendvb %mask, %X, %Y, %dst   ==  dst = mask ? X : Y
# (the register named by the imm8 mask field is printed first).
# ---------------------------------------------------------------------------

    .text
    .align  16
    .globl  sort8
    .type   sort8, @function

# ---- macro: sort the adjacent qword-lane pairs (0,1) and (2,3) of \reg ---
    .macro adjsort reg
    vpermq    $0xB1, \reg, %ymm2          /* t = [r1,r0,r3,r2]        */
    vpcmpgtq  %ymm2, \reg, %ymm3          /* m = r > t, per pair      */
    vpblendvb %ymm3, %ymm2, \reg, %ymm4   /* lo = min (both lanes)    */
    vpblendvb %ymm3, \reg, %ymm2, %ymm5   /* hi = max (both lanes)    */
    vpblendvb %ymm8, %ymm5, %ymm4, \reg   /* lanes = [min,max,min,max]*/
    .endm

# ---- macro: sort the stride-2 pairs (0,2) and (1,3) of \reg -------------
    .macro str2sort reg
    vpermq    $0x4E, \reg, %ymm2          /* t = [r2,r3,r0,r1]        */
    vpcmpgtq  %ymm2, \reg, %ymm3
    vpblendvb %ymm3, %ymm2, \reg, %ymm4   /* lo = min per pair        */
    vpblendvb %ymm3, \reg, %ymm2, %ymm5   /* hi = max per pair        */
    vpblendvb %ymm9, %ymm5, %ymm4, \reg   /* [min02,min13,max02,max13]*/
    .endm

# ---- macro: sort the single adjacent pair (1,2) inside \reg -------------
    .macro adj12 reg
    vpermq    $0xD8, \reg, %ymm2          /* t = [r0,r2,r1,r3]        */
    vpcmpgtq  %ymm2, \reg, %ymm3          /* m1 = r1>r2, m2 = r2>r1   */
    vpblendvb %ymm3, %ymm2, \reg, %ymm4   /* lo1,lo2 = min            */
    vpblendvb %ymm3, \reg, %ymm2, %ymm5   /* hi1,hi2 = max            */
    vpblendvb %ymm10, %ymm4, %ymm5, \reg  /* lane1=min, lane2=max     */
    .endm

sort8:
    /* rdx = a + 8*n  (byte offset of n qword elements = 8n) */
    lea     (%rsi,%rdi,8), %rdx

    /* loop-invariant blend masks (all-ones qwords where marked) */
    vmovdqa .Lm_odd(%rip),  %ymm8         /* [0,F,0,F]  */
    vmovdqa .Lm_l23(%rip),  %ymm9         /* [0,0,F,F]  */
    vmovdqa .Lm_l2(%rip),   %ymm10        /* [0,F,0,0]  */
    vmovdqa .Lm_even(%rip), %ymm11        /* [F,0,F,0]  */
    vmovdqa .Lm_l01(%rip),  %ymm12        /* [F,F,0,0]  */
    vmovdqa .Lm_l3(%rip),   %ymm13        /* [0,0,0,F]  */
    vmovdqa .Lm_l0(%rip),   %ymm14        /* [F,0,0,0]  */

    /* pre-test: never taken for valid n >= 8, defensive for n == 0 */
    cmp     %rdx, %rsi
    jae     .Ldone

.Lloop:
    vmovdqu (%rsi),    %ymm0              /* v[0..3] */
    vmovdqu 32(%rsi),  %ymm1              /* v[4..7] */

    # Layer A -- {0,1}{2,3}{4,5}{6,7}
    adjsort  %ymm0
    adjsort  %ymm1

    # Layer B -- {0,2}{1,3}{4,6}{5,7}
    str2sort %ymm0
    str2sort %ymm1

    # Layer C -- {1,2}{5,6}
    adj12    %ymm0
    adj12    %ymm1

    # Layer D -- {0,4}{1,5}{2,6}{3,7}: min -> ymm0 lane i, max -> ymm1 lane i
    vpcmpgtq  %ymm1, %ymm0, %ymm3         /* m = v[i] > v[i+4]            */
    vpblendvb %ymm3, %ymm1, %ymm0, %ymm2  /* min: m ? v[i+4] : v[i]       */
    vpblendvb %ymm3, %ymm0, %ymm1, %ymm4  /* max: m ? v[i] : v[i+4]       */
    vmovdqa   %ymm2, %ymm0
    vmovdqa   %ymm4, %ymm1

    # Layer E -- {1,4}{3,6}: original ymm0/ymm1 used for both sides
    vpermq    $0xA0, %ymm1, %ymm2         /* wA = [v4,v4,v6,v6]           */
    vpcmpgtq  %ymm2, %ymm0, %ymm3         /* lanes1,3: v1>v4, v3>v6       */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* loE: lanes 1,3 = min         */
    vpermq    $0xF5, %ymm0, %ymm2         /* wB = [v1,v1,v3,v3]           */
    vpcmpgtq  %ymm1, %ymm2, %ymm3         /* lane0: v1>v4, lane2: v3>v6   */
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm5  /* hiE: lanes 0,2 = max         */
    vpblendvb %ymm8,  %ymm4, %ymm0, %ymm0 /* ymm0 lanes 1,3 <- min        */
    vpblendvb %ymm11, %ymm5, %ymm1, %ymm1 /* ymm1 lanes 0,2 <- max        */

    # Layer F -- {2,4}{3,5}
    vpermq    $0x44, %ymm1, %ymm2         /* wA = [v4,v5,v4,v5]           */
    vpcmpgtq  %ymm2, %ymm0, %ymm3         /* lane2: v2>v4, lane3: v3>v5   */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* loF: lanes 2,3 = min         */
    vpermq    $0xEE, %ymm0, %ymm2         /* wB = [v2,v3,v2,v3]           */
    vpcmpgtq  %ymm1, %ymm2, %ymm3         /* lane0: v2>v4, lane1: v3>v5   */
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm5  /* hiF: lanes 0,1 = max         */
    vpblendvb %ymm9,  %ymm4, %ymm0, %ymm0 /* ymm0 lanes 2,3 <- min        */
    vpblendvb %ymm12, %ymm5, %ymm1, %ymm1 /* ymm1 lanes 0,1 <- max        */

    # Layer G -- {3,4}
    vpermq    $0x24, %ymm1, %ymm2         /* wA = [v4,v5,v6,v4]           */
    vpcmpgtq  %ymm2, %ymm0, %ymm3         /* lane3: v3>v4                 */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* loG: lane3 = min             */
    vpermq    $0xE7, %ymm0, %ymm2         /* wB = [v3,v1,v2,v3]           */
    vpcmpgtq  %ymm1, %ymm2, %ymm3         /* lane0: v3>v4                 */
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm5  /* hiG: lane0 = max             */
    vpblendvb %ymm13, %ymm4, %ymm0, %ymm0 /* ymm0 lane3 <- min            */
    vpblendvb %ymm14, %ymm5, %ymm1, %ymm1 /* ymm1 lane0 <- max            */

    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)
    add     $64, %rsi
    cmp     %rdx, %rsi
    jb      .Lloop

.Ldone:
    vzeroupper
    ret
    .size sort8, .-sort8

# ---------------------------------------------------------------------------
# .rodata: per-qword blend masks (32 bytes, 32-byte aligned each)
# ---------------------------------------------------------------------------
    .section .rodata,"a",@progbits
    .align  32
.Lm_odd:                              # ones in qword lanes 1,3
    .quad 0, -1, 0, -1
.Lm_l23:                              # ones in qword lanes 2,3
    .quad 0, 0, -1, -1
.Lm_l2:                               # ones in qword lane 1
    .quad 0, -1, 0, 0
.Lm_even:                             # ones in qword lanes 0,2
    .quad -1, 0, -1, 0
.Lm_l01:                              # ones in qword lanes 0,1
    .quad -1, -1, 0, 0
.Lm_l3:                               # ones in qword lane 3
    .quad 0, 0, 0, -1
.Lm_l0:                               # ones in qword lane 0
    .quad -1, 0, 0, 0
