/*
 * sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 elements of a[] into ascending order,
 * in place.  n is a positive multiple of 8; a[] holds n signed 64-bit values.
 * All accesses are unaligned 256-bit loads/stores.  No other function is
 * called.  AVX2 only (no AVX-512).
 *
 * Algorithm for each block of 8 elements:
 *
 *      x = a[0..3], y = a[4..7]        (two ymm registers, 4 x int64)
 *
 *  1. Sort the 4 lanes of x and of y ascending with the 5-comparator
 *     network  (0,1)(2,3) | (0,2)(1,3) | (1,2)   -- sort4.
 *  2. Bitonic merge of the two sorted halves:
 *        r = reverse(y)                 ->  x asc, r desc  => bitonic 8-seq
 *        U = min(x, r),  V = max(x, r)  (half cleaner: every element of U is
 *                                        <= every element of V, U and V are
 *                                        bitonic)
 *        sort U and V with the 2-stage network (0,2)(1,3) | (0,1)(2,3)
 *        U -> a[0..3], V -> a[4..7] (ascending)
 *
 * Implementation of a "compare/exchange":
 *   - between the same lane of two registers : vpminsq / vpmaxsq give the
 *     two results directly (lane i of the min / max register).
 *   - between two lanes of one register : vpermq copies the other lane into
 *     the lane being compared, then vpminsq / vpmaxsq and vpblendd pick the
 *     min on the low lane of the pair and the max on the high lane.
 *
 * vpermq lane permutations used (dst[i] = src[(imm >> 2i) & 3]):
 *   0xB1 = (1,0,3,2)   0x4E = (2,3,0,1)   0xD8 = (0,2,1,3)   0x1B = (3,2,1,0)
 * vpblendd masks (bit set -> take the "max" operand), one bit per dword:
 *   0xCC -> 64-bit lanes 1,3     0xF0 -> lanes 2,3     0x30 -> lane 2
 */

        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        leaq    (%rsi,%rdi,8), %rdx     /* rdx = one past the last element */
        cmpq    %rdx, %rsi
        jae     .Ldone                  /* nothing to do (n <= 0) */

        .p2align 4
.Lblock:
        vmovdqu (%rsi), %ymm0           /* x = a[0..3] */
        vmovdqu 32(%rsi), %ymm1         /* y = a[4..7] */

        /* -------- sort x  (network (0,1)(2,3) | (0,2)(1,3) | (1,2)) ------- */
        /* (0,1)(2,3) : perm (1,0,3,2), maxs go to lanes 1 and 3 */
        vpermq  $0xB1, %ymm0, %ymm2
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm4
        vpblendd $0xCC, %ymm4, %ymm3, %ymm0

        /* (0,2)(1,3) : perm (2,3,0,1), maxs go to lanes 2 and 3 */
        vpermq  $0x4E, %ymm0, %ymm2
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0

        /* (1,2) : perm (0,2,1,3), max goes to lane 2 */
        vpermq  $0xD8, %ymm0, %ymm2
        vpminsq %ymm2, %ymm0, %ymm3
        vpmaxsq %ymm2, %ymm0, %ymm4
        vpblendd $0x30, %ymm4, %ymm3, %ymm0     /* x sorted ascending */

        /* -------- sort y  (same 5-comparator network) --------------------- */
        vpermq  $0xB1, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm4
        vpblendd $0xCC, %ymm4, %ymm3, %ymm1

        vpermq  $0x4E, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm1

        vpermq  $0xD8, %ymm1, %ymm2
        vpminsq %ymm2, %ymm1, %ymm3
        vpmaxsq %ymm2, %ymm1, %ymm4
        vpblendd $0x30, %ymm4, %ymm3, %ymm1     /* y sorted ascending */

        /* -------- bitonic merge of x (asc) and y (asc) -------------------- */
        vpermq  $0x1B, %ymm1, %ymm2     /* r = reverse(y): x asc, r desc */
        vpminsq %ymm2, %ymm0, %ymm3     /* U = half of the 4 smallest    */
        vpmaxsq %ymm2, %ymm0, %ymm4     /* V = half of the 4 largest     */

        /* sort U (bitonic 4): (0,2)(1,3) | (0,1)(2,3) */
        vpermq  $0x4E, %ymm3, %ymm2
        vpminsq %ymm2, %ymm3, %ymm5
        vpmaxsq %ymm2, %ymm3, %ymm0
        vpblendd $0xF0, %ymm0, %ymm5, %ymm3

        vpermq  $0xB1, %ymm3, %ymm2
        vpminsq %ymm2, %ymm3, %ymm5
        vpmaxsq %ymm2, %ymm3, %ymm0
        vpblendd $0xCC, %ymm0, %ymm5, %ymm3     /* a[0..3] sorted */

        /* sort V (bitonic 4): (0,2)(1,3) | (0,1)(2,3) */
        vpermq  $0x4E, %ymm4, %ymm2
        vpminsq %ymm2, %ymm4, %ymm5
        vpmaxsq %ymm2, %ymm4, %ymm0
        vpblendd $0xF0, %ymm0, %ymm5, %ymm4

        vpermq  $0xB1, %ymm4, %ymm2
        vpminsq %ymm2, %ymm4, %ymm5
        vpmaxsq %ymm2, %ymm4, %ymm0
        vpblendd $0xCC, %ymm0, %ymm5, %ymm4     /* a[4..7] sorted */

        vmovdqu %ymm3, (%rsi)           /* write back a[0..3] */
        vmovdqu %ymm4, 32(%rsi)         /* write back a[4..7] */

        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .Lblock

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section        .note.GNU-stack,"",@progbits
