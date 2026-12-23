/* sort8.S -- GNU assembler, AT&T syntax, x86-64 System V
 *
 * void sort8(long n, long *a)
 *   rdi = a, rsi = n (positive multiple of 8)
 *
 * Sorts each 8-element group in place using a bitonic sorting network
 * (24 compare-exchanges) implemented with AVX2.
 *
 * Layout idea: a pair of registers E (even elements e0,e2,e4,e6) and
 * O (odd elements e1,e3,e5,e7).  Each qword lane k of E,O holds the
 * pair of elements (2k, 2k+1).
 *   - cross-register compare-exchange : lanes (even,odd) of same index
 *   - in-register permuting compare-exchange: pairs at lane distance 1
 *     or 2 inside E (and O), using a pair-swap permute + a compare whose
 *     per-pair flag is broadcast to both lanes of the pair.
 * Every comparator is branchless; a "direction mask" (vpblendvb with a
 * preloaded constant) implements the mixed ascending/descending halves
 * of the bitonic network.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        /* number of groups = n / 8 */
        movq    %rsi, %rax
        shrq    $3, %rax

        /* preloaded direction masks (all-ones per qword = "descending") */
        vmovdqu .Lddm(%rip), %ymm7      /* lanes 0,1 asc ; lanes 2,3 desc */
        vmovdqu .Lddx(%rip), %ymm8      /* lane0 asc, lane1 desc, lane2 desc, lane3 asc */

.Lloop:
        /* ---------- load group, split even/odd ---------- */
        /* E = (e0,e2,e4,e6)   O = (e1,e3,e5,e7) */
        vmovdqu (%rdi), %ymm2           /* e0 e1 e2 e3 */
        vmovdqu 32(%rdi), %ymm3         /* e4 e5 e6 e7 */
        vpermq  $0x88, %ymm2, %ymm0     /* e0 e2 e0 e2 */
        vpermq  $0xdd, %ymm2, %ymm1     /* e1 e3 e1 e3 */
        vpermq  $0x88, %ymm3, %ymm2     /* e4 e6 e4 e6 */
        vpermq  $0xdd, %ymm3, %ymm3     /* e5 e7 e5 e7 */
        vpblendd $0xf0, %ymm2, %ymm0, %ymm0
        vpblendd $0xf0, %ymm3, %ymm1, %ymm1

        /* ---------- stage A: (0,1)^a (2,3)^d (4,5)^d (6,7)^a ---------- */
        /* cross-register CE on lanes (e_{2k}, e_{2k+1}), dir per lane */
        vpcmpgtq %ymm1, %ymm0, %ymm4        /* flag = E > O  per pair */
        vpblendvb %ymm4, %ymm1, %ymm0, %ymm3 /* min per pair */
        vpblendvb %ymm4, %ymm0, %ymm1, %ymm6 /* max per pair */
        vpblendvb %ymm8, %ymm6, %ymm3, %ymm0 /* E = dir ? max : min */
        vpblendvb %ymm8, %ymm3, %ymm6, %ymm1 /* O = dir ? min : max */

        /* ---------- stage B: (0,2)^a (1,3)^a (4,6)^d (5,7)^d ---------- */
        /* in-register lane-distance-1 CE, dir per lane-pair */
        vpermq  $0xb1, %ymm0, %ymm2     /* swapped copy of E */
        vpcmpgtq %ymm2, %ymm0, %ymm5    /* flags (complement in partner lane) */
        vpermq  $0xa0, %ymm5, %ymm4     /* broadcast pair-flag to both lanes */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm3 /* min */
        vpblendvb %ymm4, %ymm0, %ymm2, %ymm6 /* max */
        vpblendvb %ymm7, %ymm6, %ymm3, %ymm0 /* E = dir ? max : min */
        vpermq  $0xb1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpermq  $0xa0, %ymm5, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm6
        vpblendvb %ymm7, %ymm6, %ymm3, %ymm1 /* O = dir ? max : min */

        /* ---------- stage C: (0,1)^a (2,3)^a (4,5)^d (6,7)^d ---------- */
        /* now: first 4 elements sorted asc, last 4 sorted desc */
        vpcmpgtq %ymm1, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm1, %ymm0, %ymm3
        vpblendvb %ymm4, %ymm0, %ymm1, %ymm6
        vpblendvb %ymm7, %ymm6, %ymm3, %ymm0
        vpblendvb %ymm7, %ymm3, %ymm6, %ymm1

        /* ---------- stage D (half-cleaner): (0,4)^a (2,6)^a (1,5)^a (3,7)^a ---------- */
        /* in-register lane-distance-2 CE, all ascending */
        vpermq  $0x4e, %ymm0, %ymm2     /* swapped copy of E (lanes 0<->2, 1<->3) */
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpermq  $0x44, %ymm5, %ymm4     /* broadcast pair-flags */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0 /* E = min per pair */
        vpermq  $0x4e, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpermq  $0x44, %ymm5, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1 /* O = min per pair */

        /* ---------- stage E: (0,2)^a (1,3)^a (4,6)^a (5,7)^a ---------- */
        vpermq  $0xb1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpermq  $0xa0, %ymm5, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0
        vpermq  $0xb1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpermq  $0xa0, %ymm5, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1

        /* ---------- stage F: (0,1)^a (2,3)^a (4,5)^a (6,7)^a ---------- */
        vmovdqa %ymm1, %ymm2
        vpcmpgtq %ymm1, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm0, %ymm1, %ymm1  /* O = max */
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0  /* E = min */

        /* ---------- interleave back and store ---------- */
        vpunpcklqdq %ymm1, %ymm0, %ymm3 /* e0 e1 e4 e5 */
        vpunpckhqdq %ymm1, %ymm0, %ymm2 /* e2 e3 e6 e7 */
        vperm2i128 $0x20, %ymm2, %ymm3, %ymm4 /* e0 e1 e2 e3 */
        vperm2i128 $0x31, %ymm2, %ymm3, %ymm5 /* e4 e5 e6 e7 */
        vmovdqu %ymm4, (%rdi)
        vmovdqu %ymm5, 32(%rdi)

        addq    $64, %rdi
        subq    $1, %rax
        jne     .Lloop
        ret
        .size   sort8, .-sort8

        .section .rodata
        .p2align 4
.Lddm:  .long 0, 0, 0, 0, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff
.Lddx:  .long 0, 0, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0, 0
