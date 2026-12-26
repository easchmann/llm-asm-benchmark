/*  sort8.S — sort each consecutive group of 8 signed 64-bit elements.
 *
 *  void sort8(long n, long *a)
 *  System V AMD64: n in RDI, a in RSI.
 *
 *  Strategy (per 64-byte group, fully in registers, no stack traffic):
 *    ymm0 = elements 0..3, ymm1 = elements 4..7 of the group.
 *
 *    1) Sort ymm0 and ymm1 independently ascending with the classic
 *       5-comparator network for 4 elements, all comparators "min in
 *       the lower-index lane":
 *            (0,1)(2,3)  pair sort        -> vpermq 0xB1  ([1,0,3,2])
 *            (0,2)(1,3)  stride-2 sort    -> vpermq 0x4E  ([2,3,0,1])
 *            (1,2)       middle fix-up    -> vpermq 0xD8  ([0,2,1,3])
 *    2) Bitonic merge of the two sorted halves:
 *            r = reverse(y1); compare ymm0 vs r; mins stay in ymm0
 *            (bitonic, peak), maxes go (re-reversed) into ymm1
 *            (bitonic, valley).
 *    3) Bitonic-merge stages inside each half:
 *            stride-2 (0,2)(1,3) then adjacent (0,1)(2,3), mins in the
 *            lower lane — valid for any bitonic orientation.
 *
 *  Compare-exchange primitive for comparators that keep both results
 *  inside one register:
 *      t = vpermq(y, imm)            ; partner values
 *      m = vpcmpgtq(y, t)            ; signed "y > t" per qword lane
 *      m ^= CONST                    ; invert lanes where the MAX side
 *                                    ; must be written back
 *      y = vblendvpd(mask=m, sel=t, else=y)
 *  vpcmpgtq masks contain all-ones/zero per qword, so vblendvpd (which
 *  only inspects the sign bit of each qword) selects correctly.
 *
 *  Full signed range handled by vpcmpgtq; equal elements swap nowhere
 *  (mask 0 keeps original lanes) — harmless for sorting.
 *
 *  Preconditions relied upon: n is a positive multiple of 8. Groups are
 *  exactly two YMM vectors, loads precede stores (no RAW hazard across
 *  iterations), no alignment assumed on a (vmovdqu everywhere).
 */

    .section .rodata
    .p2align 5
/* Per-qword xor masks; 1 = invert compare mask on that 64-bit lane */
.Lk_pair:                       /* pair sort: max must land in lanes 1,3  */
    .quad 0, -1, 0, -1
.Lk_cross:                      /* stride-2: max must land in lanes 2,3   */
    .quad 0, 0, -1, -1
.Lk_mid:                        /* (1,2) fix-up: max must land in lane 2  */
    .quad 0, 0, -1, 0

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    shrq    $3, %rdi            /* group counter = n / 8                  */
    vmovdqa .Lk_pair(%rip),  %ymm8
    vmovdqa .Lk_cross(%rip), %ymm9
    vmovdqa .Lk_mid(%rip),   %ymm10

.Lgroup:
    vmovdqu (%rsi),  %ymm0      /* e0..e3 */
    vmovdqu 32(%rsi), %ymm1     /* e4..e7 */

    /* ---- sort ymm0 ascending (elements 0..3) ---- */
    vpermq  $0xB1, %ymm0, %ymm2         /* [1,0,3,2] pair partners        */
    vpcmpgtq %ymm2, %ymm0, %ymm3        /* m = y0 > t                     */
    vpxor   %ymm8, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0/* y0 = m' ? t : y0               */

    vpermq  $0x4E, %ymm0, %ymm2         /* [2,3,0,1] stride-2 partners    */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    vpermq  $0xD8, %ymm0, %ymm2         /* [0,2,1,3] (1,2) fix-up         */
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    /* ---- sort ymm1 ascending (elements 4..7) ---- */
    vpermq  $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm8, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    vpermq  $0xD8, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    /* ---- bitonic merge setup: cross-compare y0 with reversed y1 ---- */
    vpermq  $0x1B, %ymm1, %ymm2         /* r = [3,2,1,0] reversed y1      */
    vpcmpgtq %ymm2, %ymm0, %ymm3        /* m = y0 > r                     */
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4 /* min side -> y4 (bitonic, peak)*/
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5 /* max side (still reversed)     */
    vmovdqa  %ymm4, %ymm0
    vpermq  $0x1B, %ymm5, %ymm1         /* un-reverse -> bitonic (valley) */

    /* ---- merge stage A: stride-2 comparators in each half ---- */
    vpermq  $0x4E, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    /* ---- merge stage B: adjacent comparators in each half ---- */
    vpermq  $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm8, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    vpermq  $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm8, %ymm3, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    /* ---- store the group back in place ---- */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup

    vzeroupper
    ret
    .size sort8, .-sort8
