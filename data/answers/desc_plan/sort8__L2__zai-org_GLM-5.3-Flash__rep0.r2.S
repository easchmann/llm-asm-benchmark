# sort8(long n, long *a) -- GNU as, AT&T syntax, x86-64 SysV
#
# Sorts each consecutive group of 8 longs into ascending order using the
# fixed bitonic sorting network for 8 elements, executed on AVX2 256-bit
# vectors (4 longs each).
#
#   rdi = n  (number of longs, positive multiple of 8)
#   rsi = a  (pointer to the array)
#
# Per group:  A = a[8g..8g+3] in ymm0 (lane i = element 8g+i),
#             B = a[8g+4..8g+7] in ymm1 (lane i = element 8g+4+i).
#
# Network (asc = min goes to lower element index):
#   stage 1, d=1: (0,1)(2,3) asc in A;  (4,5)(6,7) desc in B
#   stage 2, d=2: (0,2)(1,3) asc in A;  (4,6)(5,7) desc in B
#   stage 3, d=1: (0,1)(2,3) asc in A;  (4,5)(6,7) desc in B
#                 -> A ascending, B descending => group is bitonic
#   stage 4, d=4: (i,i+4) min->A, max->B (elementwise across the halves)
#   stage 5, d=2: asc in A and B
#   stage 6, d=1: asc in A and B
#                 -> group fully ascending in memory
#
# Signed 64-bit compare-exchange per half-vector:
#   P = vpermq partner permutation of X
#   m = vpcmpgtq: per-lane mask, true where X > P (all bytes set)
#   M = vpblendvb: m ? P : X   (per-lane MINIMUM)
#   H = vpblendvb: m ? X : P   (per-lane MAXIMUM)
#   result = vpblendd imm8: picks min lanes / max lanes per position.
#   Ascending needs min at some lanes and max at the partner lanes -- taking
#   the min for BOTH lanes would collapse the pair, so M and H must both be
#   explicitly built and selected.  The vpblendd immediate selects whole
#   64-bit lanes (both 32-bit sublanes from the same vector).
#   vpblendd/AT&T: dst = imm-bit ? 1st-source : 2nd-source.
#
# vpblendvb AT&T order: mask, choose-on-true, choose-on-false, dst.
# vpcmpgtq  AT&T order: src2, src1, dst  => dst = src1 > src2 (signed).
#
# No callee-saved register is touched; no stack frame. vzeroupper before ret.

    .text
    .globl sort8
    .type  sort8, @function

sort8:
    /* end pointer: rdx = a + 8*n bytes */
    lea     (%rsi,%rdi,8), %rdx

.Lloop:
    /* load the 8-element group */
    vmovdqu (%rsi), %ymm0              /* elements 8g+0..8g+3 */
    vmovdqu 32(%rsi), %ymm1            /* elements 8g+4..8g+7 */

    /* ---------- stage 1: distance 1, A ascending, B descending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4        /* adjacent-lane partner of A */
    vpcmpgtq %ymm4, %ymm0, %ymm5       /* m = A > P, per lane */
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm2 /* M = per-lane min */
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm3 /* H = per-lane max */
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0 /* asc: lanes 1,3 take max */

    vpermq  $0xB1, %ymm1, %ymm4        /* adjacent-lane partner of B */
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm1, %ymm2
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm1 /* desc: lanes 0,2 take max */

    /* ---------- stage 2: distance 2, A ascending, B descending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4        /* half-vector partner of A */
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm2
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0 /* asc: lanes 2,3 take max */

    vpermq  $0x4E, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm1, %ymm2
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm3
    vpblendd $0x0F, %ymm3, %ymm2, %ymm1 /* desc: lanes 0,1 take max */

    /* ---------- stage 3: distance 1, A ascending, B descending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm2
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0 /* asc */
    /* A is now sorted ascending, B descending: group is bitonic */

    vpermq  $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm1, %ymm2
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm1 /* desc */

    /* ---------- stage 4: distance 4 across the two halves ---------- */
    vpcmpgtq %ymm1, %ymm0, %ymm5       /* m = A > B, per lane */
    vpblendvb %ymm5, %ymm0, %ymm1, %ymm4 /* max = m ? A : B -> ymm4 */
    vpblendvb %ymm5, %ymm1, %ymm0, %ymm0 /* min = m ? B : A -> ymm0 */
    vmovdqa  %ymm4, %ymm1              /* B gets the max halves */

    /* ---------- stage 5: distance 2, both ascending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm2
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0 /* asc */

    vpermq  $0x4E, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm1, %ymm2
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm1 /* asc */

    /* ---------- stage 6: distance 1, both ascending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm0, %ymm2
    vpblendvb %ymm5, %ymm0, %ymm4, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0 /* asc */

    vpermq  $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm5
    vpblendvb %ymm5, %ymm4, %ymm1, %ymm2
    vpblendvb %ymm5, %ymm1, %ymm4, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm1 /* asc */
    /* group fully sorted ascending in memory */

    /* store the sorted group back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* advance to the next group (64 bytes = 8 longs) and loop */
    add     $64, %rsi
    cmp     %rdx, %rsi
    jb      .Lloop

    vzeroupper
    ret

    .size sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
