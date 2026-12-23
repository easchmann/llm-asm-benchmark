/*
 * sort8.S --- in-place sorting of consecutive groups of 8 longs.
 *
 * void sort8(long n, long *a)
 *   rdi = n   (positive multiple of 8)
 *   rsx = a   (in/out)
 *
 * For every group of 8 elements, an odd-even transposition sorting
 * network of depth 8 is executed on AVX2 registers:
 *   E (ymm2) = {a[0], a[2], a[4], a[6]}   even-indexed slots
 *   O (ymm3) = {a[1], a[3], a[5], a[7]}   odd-indexed slots
 * Compare-exchange always sends the minimum to the lower slot index.
 * Every elementwise compare-exchange is done with a signed 64-bit
 * compare (vpcmpgtq) plus two vpblendvb (min / max).
 */
        .text
        .globl  sort8
        .type   sort8, @function

/* Even phase: compare-exchange (0,1),(2,3),(4,5),(6,7).
 * Pair i is (E[i], O[i]); min -> E[i] (lower slot), max -> O[i].
 * E' = (O > E) ? O : E ; O' = (E > O) ? E : O                       */
        .macro  SORTEV
        vpcmpgtq   %ymm3, %ymm2, %ymm5      /* mask = E > O           */
        vmovdqa    %ymm2, %ymm6             /* save original E        */
        vpblendvb  %ymm5, %ymm3, %ymm2, %ymm2 /* E <- min(E,O)       */
        vpblendvb  %ymm5, %ymm6, %ymm3, %ymm3 /* O <- max(E,O)       */
        .endm

/* Odd phase: compare-exchange (1,2),(3,4),(5,6).
 * Pairs are (O[i], E[i+1]); min -> O[i], max -> E[i+1].
 * Rotate E left by one lane: F = {e2,e4,e6,e0}, compare O vs F
 * elementwise; result minima stay in O, maxima go to shifted lanes
 * of E. Dead lane 3 of the comparison mask is forced to zero (vpand),
 * which preserves O[3] (=a7) and lets F[3] (=e0) feed E's lane 0.   */
        .macro  SORTRD
        vpermq     $0x39, %ymm2, %ymm4      /* F = {E1,E2,E3,E0}      */
        vpcmpgtq   %ymm4, %ymm3, %ymm5      /* mask = O > F           */
        vmovdqa    %ymm3, %ymm6             /* save original O        */
        vpand      %ymm7, %ymm5, %ymm5      /* zero mask lane 3       */
        vpblendvb  %ymm5, %ymm4, %ymm3, %ymm3 /* O <- min (lane3 kept)*/
        vpblendvb  %ymm5, %ymm6, %ymm4, %ymm4 /* {max12,max34,max56,e0}*/
        vpermq     $0x93, %ymm4, %ymm2      /* E <- {e0, m12, m34, m56}*/
        .endm

        .p2align 5
sort8:
        movq    %rdi, %rcx              /* n                        */
        shrq    $3, %rcx                /* number of 8-element groups */
        jz      .Ldone
        movq    %rsi, %rdx              /* pointer to a             */
        vmovdqa .Lk_mask(%rip), %ymm7   /* {-1,-1,-1,0}             */

        .p2align 4
.Lloop:
        /* ---- load group, build E/O registers ---- */
        vmovdqu    (%rdx), %ymm0           /* {a0,a1,a2,a3}          */
        vmovdqu    32(%rdx), %ymm1         /* {a4,a5,a6,a7}          */
        vpunpcklqdq %ymm1, %ymm0, %ymm2    /* {a0,a4,a2,a6}         */
        vpunpckhqdq %ymm1, %ymm0, %ymm3    /* {a1,a5,a3,a7}         */
        vpermq     $0xD8, %ymm2, %ymm2     /* E = {a0,a2,a4,a6}     */
        vpermq     $0xD8, %ymm3, %ymm3     /* O = {a1,a3,a5,a7}     */

        /* ---- 8-phase odd-even transposition network ---- */
        SORTEV                              /* phase 0: (0,1)(2,3)(4,5)(6,7) */
        SORTRD                              /* phase 1: (1,2)(3,4)(5,6)      */
        SORTEV                              /* phase 2: (0,1)(2,3)(4,5)(6,7) */
        SORTRD                              /* phase 3: (1,2)(3,4)(5,6)      */
        SORTEV                              /* phase 4: (0,1)(2,3)(4,5)(6,7) */
        SORTRD                              /* phase 5: (1,2)(3,4)(5,6)      */
        SORTEV                              /* phase 6: (0,1)(2,3)(4,5)(6,7) */
        SORTRD                              /* phase 7: (1,2)(3,4)(5,6)      */

        /* ---- rebuild natural order and store ---- */
        vpunpcklqdq %ymm3, %ymm2, %ymm4     /* {a0,a1,a4,a5}          */
        vpunpckhqdq %ymm3, %ymm2, %ymm5     /* {a2,a3,a6,a7}          */
        vperm2i128  $0x20, %ymm5, %ymm4, %ymm0  /* {a0,a1,a2,a3}      */
        vperm2i128  $0x31, %ymm5, %ymm4, %ymm1  /* {a4,a5,a6,a7}      */
        vmovdqu    %ymm0, (%rdx)
        vmovdqu    %ymm1, 32(%rdx)

        addq    $64, %rdx
        decq    %rcx
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .rodata
        .p2align 5
.Lk_mask:
        .quad   -1, -1, -1, 0
