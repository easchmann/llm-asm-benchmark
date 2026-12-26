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
# Signed 64-bit compare-exchange without AVX-512:
# vpcmpgtq (AVX2) produces a per-lane mask (-1 where x > partner); the min
# and max are then selected with vpblendvb (AVX2, register-controlled byte
# blend).  Since every byte of a true lane's mask is set, the blend picks a
# whole 64-bit lane from one source, never splitting a long.
# NOTE: vpminsq/vpmaxsq are AVX-512 (+VL) instructions and SIGILL on AVX2
# hardware, which is why they are NOT used here.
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
    vpcmpgtq %ymm4, %ymm0, %ymm2       /* m = A > P, per lane */
    vpblendvb %ymm2, %ymm4, %ymm0, %ymm0 /* A = m ? P : A  (min to low) */
    vpermq  $0xB1, %ymm1, %ymm4        /* adjacent-lane partner of B */
    vpcmpgtq %ymm4, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm4, %ymm1 /* B = m ? B : P  (max to low: desc) */

    /* ---------- stage 2: distance 2, A ascending, B descending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4        /* half-vector partner of A */
    vpcmpgtq %ymm4, %ymm0, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm0, %ymm0 /* asc */
    vpermq  $0x4E, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm4, %ymm1 /* desc */

    /* ---------- stage 3: distance 1, A ascending, B descending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm0, %ymm0 /* asc */
    vpermq  $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm1, %ymm4, %ymm1 /* desc */
    /* now A is sorted ascending, B descending => whole group is bitonic */

    /* ---------- stage 4: distance 4 across the two halves ---------- */
    vpcmpgtq %ymm1, %ymm0, %ymm2        /* m = A > B, per lane */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm3 /* tmp = m ? B : A = min -> low   */
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm1 /* B   = m ? A : B = max -> high  */
    vmovdqa  %ymm3, %ymm0

    /* ---------- stage 5: distance 2, both ascending ---------- */
    vpermq  $0x4E, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm0, %ymm0 /* asc */
    vpermq  $0x4E, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm1, %ymm1 /* asc */

    /* ---------- stage 6: distance 1, both ascending ---------- */
    vpermq  $0xB1, %ymm0, %ymm4
    vpcmpgtq %ymm4, %ymm0, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm0, %ymm0 /* asc */
    vpermq  $0xB1, %ymm1, %ymm4
    vpcmpgtq %ymm4, %ymm1, %ymm2
    vpblendvb %ymm2, %ymm4, %ymm1, %ymm1 /* asc */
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
