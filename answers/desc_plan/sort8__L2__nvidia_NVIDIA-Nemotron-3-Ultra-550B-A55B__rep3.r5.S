/* sort8.S - AVX2 implementation of sorting 8-element groups in place */

.section .rodata.cst16, "a", @progbits
.align 32
.Lmask_lo:      .quad -1, -1, 0, 0          /* lanes 0,1 */
.Lmask_hi:      .quad 0, 0, -1, -1          /* lanes 2,3 */
.Lmask_even:    .quad -1, 0, -1, 0          /* lanes 0,2 */
.Lmask_odd:     .quad 0, -1, 0, -1          /* lanes 1,3 */
.Lmask_l1:      .quad 0, -1, 0, 0           /* lane 1 */
.Lmask_l2:      .quad 0, 0, -1, 0           /* lane 2 */
.Lmask_l0:      .quad -1, 0, 0, 0           /* lane 0 */
.Lmask_l3:      .quad 0, 0, 0, -1           /* lane 3 */

.text
.globl sort8
.type sort8, @function
.align 16

sort8:
    /* RDI = n (number of elements, multiple of 8) */
    /* RSI = pointer to array of long (int64) */

    /* Save callee-saved YMM registers (YMM6-YMM13) */
    subq    $256, %rsp
    vmovdqu %ymm6, 0(%rsp)
    vmovdqu %ymm7, 32(%rsp)
    vmovdqu %ymm8, 64(%rsp)
    vmovdqu %ymm9, 96(%rsp)
    vmovdqu %ymm10, 128(%rsp)
    vmovdqu %ymm11, 160(%rsp)
    vmovdqu %ymm12, 192(%rsp)
    vmovdqu %ymm13, 224(%rsp)

    /* Load constant masks into YMM6-YMM13 */
    vmovdqa .Lmask_lo(%rip), %ymm6
    vmovdqa .Lmask_hi(%rip), %ymm7
    vmovdqa .Lmask_even(%rip), %ymm8
    vmovdqa .Lmask_odd(%rip), %ymm9
    vmovdqa .Lmask_l1(%rip), %ymm10
    vmovdqa .Lmask_l2(%rip), %ymm11
    vmovdqa .Lmask_l0(%rip), %ymm12
    vmovdqa .Lmask_l3(%rip), %ymm13

    shrq    $3, %rdi            /* rdi = number of groups (n/8) */
    testq   %rdi, %rdi
    jz      .Lrestore           /* n>0 per spec, but safe */

.Lgroup_loop:
    /* Load 8 elements (64 bytes) into ymm0 (0-3) and ymm1 (4-7) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ================================================================
     * 8-element bitonic sorting network (20 comparators) using AVX2.
     * ymm0 holds indices 0-3, ymm1 holds indices 4-7.
     * Temporaries: ymm2, ymm3, ymm4.
     * Masks in ymm6-ymm13.
     * ================================================================ */

    /* ----- Stage 1: (0,1), (2,3) in ymm0; (4,5), (6,7) in ymm1 ----- */
    /* perm 0x4E = 01 00 11 10 (swap 0<->1, 2<->3) */
    vpermq  $0x4E, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpand   %ymm8, %ymm3, %ymm3      /* even lanes get min */
    vpand   %ymm9, %ymm0, %ymm0      /* odd lanes get max */
    vpor    %ymm3, %ymm0, %ymm0

    vpermq  $0x4E, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpand   %ymm8, %ymm3, %ymm3
    vpand   %ymm9, %ymm1, %ymm1
    vpor    %ymm3, %ymm1, %ymm1

    /* ----- Stage 2: (0,2), (1,3) in ymm0; (4,6), (5,7) in ymm1 ----- */
    /* perm 0xB1 = 10 11 00 01 (swap 0<->2, 1<->3) */
    vpermq  $0xB1, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm0
    vpand   %ymm6, %ymm3, %ymm3      /* low lanes (0,1) get min */
    vpand   %ymm7, %ymm0, %ymm0      /* high lanes (2,3) get max */
    vpor    %ymm3, %ymm0, %ymm0

    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm1
    vpand   %ymm6, %ymm3, %ymm3
    vpand   %ymm7, %ymm1, %ymm1
    vpor    %ymm3, %ymm1, %ymm1

    /* ----- Stage 3: (1,2) in ymm0; (5,6) in ymm1 ----- */
    /* perm 0xC9 = 11 00 10 01 (lane1->0, lane2->1, lane0->2, lane3->3) */
    vpermq  $0xC9, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm2
    vpand   %ymm10, %ymm3, %ymm3     /* lane 1 gets min */
    vpand   %ymm11, %ymm2, %ymm2     /* lane 2 gets max */
    vpor    %ymm3, %ymm0, %ymm0
    vpor    %ymm2, %ymm0, %ymm0

    vpermq  $0xC9, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm2
    vpand   %ymm10, %ymm3, %ymm3
    vpand   %ymm11, %ymm2, %ymm2
    vpor    %ymm3, %ymm1, %ymm1
    vpor    %ymm2, %ymm1, %ymm1

    /* ----- Stage 4: (0,4), (1,5), (2,6), (3,7) ----- */
    vpminsq %ymm0, %ymm1, %ymm2
    vpmaxsq %ymm0, %ymm1, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* ----- Stage 5: (2,4), (3,5) ----- */
    /* Compare ymm0[2,3] with ymm1[0,1] */
    /* Get ymm1[0,1] into lanes 2,3 of a temp */
    vperm2i128 $0x20, %ymm1, %ymm0, %ymm2   /* [ymm1.lo, ymm0.lo] = [4,5,0,1] */
    vpermq     $0xB1, %ymm2, %ymm2          /* [0,1,4,5] -> lanes 2,3 are 4,5 */
    vpminsq    %ymm0, %ymm2, %ymm3          /* mins at lanes 2,3 */
    vpmaxsq    %ymm0, %ymm2, %ymm4          /* maxes at lanes 2,3 */
    /* Update ymm0 lanes 2,3 with mins */
    vpand      %ymm7, %ymm3, %ymm3
    vpor       %ymm3, %ymm0, %ymm0
    /* Update ymm1 lanes 0,1 with maxes (move maxes from lanes 2,3 to 0,1) */
    vpermq     $0xB1, %ymm4, %ymm4          /* [max24, max35, max24, max35] */
    vpand      %ymm6, %ymm4, %ymm4
    vpor       %ymm4, %ymm1, %ymm1

    /* ----- Stage 6: (1,2), (3,4), (5,6) ----- */
    /* (1,2) in ymm0; (5,6) in ymm1 */
    vpermq  $0xC9, %ymm0, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm2
    vpand   %ymm10, %ymm3, %ymm3
    vpand   %ymm11, %ymm2, %ymm2
    vpor    %ymm3, %ymm0, %ymm0
    vpor    %ymm2, %ymm0, %ymm0

    vpermq  $0xC9, %ymm1, %ymm2
    vpminsq %ymm1, %ymm2, %ymm3
    vpmaxsq %ymm1, %ymm2, %ymm2
    vpand   %ymm10, %ymm3, %ymm3
    vpand   %ymm11, %ymm2, %ymm2
    vpor    %ymm3, %ymm1, %ymm1
    vpor    %ymm2, %ymm1, %ymm1

    /* (3,4): ymm0[3] and ymm1[0] */
    /* Bring ymm1[0] to lane 3 of temp */
    vpermq  $0xE4, %ymm1, %ymm2          /* reverse: [7,6,5,4] -> lane3 = ymm1[0] */
    vpminsq %ymm0, %ymm2, %ymm3          /* min at lane 3 */
    vpmaxsq %ymm0, %ymm2, %ymm4          /* max at lane 3 */
    /* Update ymm0 lane 3 with min */
    vpand   %ymm13, %ymm3, %ymm3
    vpor    %ymm3, %ymm0, %ymm0
    /* Update ymm1 lane 0 with max (move max from lane 3 to lane 0) */
    vpermq  $0x1B, %ymm4, %ymm4          /* 00 01 10 11 -> lane0 = src3 */
    vpand   %ymm12, %ymm4, %ymm4
    vpor    %ymm4, %ymm1, %ymm1

    /* ----- Stage 7: (3,4) ----- */
    /* Repeat (3,4) compare-swap */
    vpermq  $0xE4, %ymm1, %ymm2
    vpminsq %ymm0, %ymm2, %ymm3
    vpmaxsq %ymm0, %ymm2, %ymm4
    vpand   %ymm13, %ymm3, %ymm3
    vpor    %ymm3, %ymm0, %ymm0
    vpermq  $0x1B, %ymm4, %ymm4
    vpand   %ymm12, %ymm4, %ymm4
    vpor    %ymm4, %ymm1, %ymm1

    /* Store sorted 8 elements back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance to next group */
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Lrestore:
    /* Restore callee-saved YMM registers */
    vmovdqu 0(%rsp), %ymm6
    vmovdqu 32(%rsp), %ymm7
    vmovdqu 64(%rsp), %ymm8
    vmovdqu 96(%rsp), %ymm9
    vmovdqu 128(%rsp), %ymm10
    vmovdqu 160(%rsp), %ymm11
    vmovdqu 192(%rsp), %ymm12
    vmovdqu 224(%rsp), %ymm13
    addq    $256, %rsp

.Ldone:
    vzeroupper
    ret

.size sort8, .-sort8
