# sort8(long n, long *a) -- GNU as, AT&T syntax, x86-64 SysV
#
# Sorts each consecutive group of 8 longs into ascending order using a
# bitonic sorting network executed on AVX2 256-bit vectors (4 longs each).
#
#   rdi = n  (number of longs, positive multiple of 8)
#   rsi = a  (pointer to the array)
#
# Per group:  A = a[8g..8g+3] in ymm0 (lane i = element 8g+i),
#             B = a[8g+4..8g+7] in ymm1 (lane i = element 8g+4+i).
#
# Network (asc = min goes to lower element index):
#   stage 1, d=1: A asc, B desc        -> A,B each 4-sorted (B descending)
#   stage 2, d=2: A asc, B desc
#   stage 3, d=1: A asc, B desc        -> concatenation is bitonic
#   stage 4, d=4: min->A, max->B       -> halves bitonic
#   stage 5, d=2: A asc, B asc
#   stage 6, d=1: A asc, B asc         -> group fully ascending
#
# Each in-vector stage: vpermq to produce the partner vector,
# vpminsq/vpmaxsq, then vpblendd to reassemble (both 32-bit sublanes of
# each long always come from the same source register, so no long is split).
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
    vpminsq %ymm4, %ymm0, %ymm2        /* pair minima in lanes 0,2 */
    vpmaxsq %ymm4, %ymm0, %ymm3        /* pair maxima in lanes 0,2 */
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0 /* lanes 0,2=min, 1,3=max: asc */
    vpermq  $0xB1, %ymm1, %ymm4        /* adjacent-lane partner of B */
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm1 /* lanes 0,2=max, 1,3=min: desc */

    /* ---------- stage 2: distance 2, A ascending, B descending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4        /* half-vector swap partner of A */
    vpminsq %ymm4, %ymm0, %ymm2        /* minima in lanes 0,1 */
    vpmaxsq %ymm4, %ymm0, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0 /* lanes 0,1=min, 2,3=max: asc */
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0x0F, %ymm3, %ymm2, %ymm1 /* lanes 0,1=max, 2,3=min: desc */

    /* ---------- stage 3: distance 1, A ascending, B descending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0
    vpermq  $0xB1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0x33, %ymm3, %ymm2, %ymm1
    /* now A is sorted ascending, B descending => whole group is bitonic */

    /* ---------- stage 4: distance 4 across the two halves ---------- */
    vpminsq %ymm1, %ymm0, %ymm2        /* element-wise min -> low half */
    vpmaxsq %ymm1, %ymm0, %ymm3        /* element-wise max -> high half */
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* ---------- stage 5: distance 2, both ascending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm1

    /* ---------- stage 6: distance 1, both ascending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm2
    vpmaxsq %ymm4, %ymm0, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm0
    vpermq  $0xB1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm2
    vpmaxsq %ymm4, %ymm1, %ymm3
    vpblendd $0xCC, %ymm3, %ymm2, %ymm1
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
