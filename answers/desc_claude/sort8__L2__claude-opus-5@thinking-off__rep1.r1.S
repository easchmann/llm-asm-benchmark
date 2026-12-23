    .text
    .globl  sort8
    .type   sort8, @function

/* void sort8(long n, long *a)
 *
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Sorts each consecutive group of 8 longs ascending, in place.
 *
 * Batcher odd-even mergesort network for 8 inputs (19 comparators,
 * depth 6), applied to:
 *   ymm0 = a[0..3]   (lanes 0,1,2,3 -> elements 0,1,2,3)
 *   ymm1 = a[4..7]   (lanes 0,1,2,3 -> elements 4,5,6,7)
 *
 * Layers:
 *   L1: (0,1) (2,3) (4,5) (6,7)
 *   L2: (0,2) (1,3) (4,6) (5,7)
 *   L3: (1,2) (5,6)            -> each half sorted
 *   L4: (0,4) (1,5) (2,6) (3,7)
 *   L5: (2,4) (3,5)
 *   L6: (1,2) (3,4) (5,6)
 *
 * Signed 64-bit min/max emulation, given partner vector p of x:
 *   m  = vpcmpgtq(p, x)          ; m[i] = x[i] > p[i]
 *   lo = vblendvpd(m, p, x)      ; m ? p : x  = min
 *   hi = vblendvpd(m, x, p)      ; m ? x : p  = max
 *   r  = vblendpd($K, hi, lo)    ; bit i of K set -> lane i takes max
 * Non-participating lanes must satisfy p[i]==x[i] (involutive permute).
 */

sort8:
    testq   %rdi, %rdi
    jle     .Ldone
    shrq    $3, %rdi                        /* number of groups */
    jz      .Ldone

.Lloop:
    vmovdqu (%rsi), %ymm0                   /* a0 a1 a2 a3 */
    vmovdqu 32(%rsi), %ymm1                 /* a4 a5 a6 a7 */

    /* ---- L1: (0,1) (2,3) in ymm0 ; (4,5) (6,7) in ymm1 ----
       partner = swap qwords within each 128-bit half  (involution)
       upper ends are lanes 1 and 3  -> K = 0b1010 = 0xA            */
    vpermilpd $0x5, %ymm0, %ymm2            /* a1 a0 a3 a2 */
    vpermilpd $0x5, %ymm1, %ymm3            /* a5 a4 a7 a6 */

    vpcmpgtq  %ymm2, %ymm0, %ymm4           /* x > p */
    vpcmpgtq  %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6    /* min */
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7    /* max */
    vblendpd  $0xA, %ymm7, %ymm6, %ymm0

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0xA, %ymm7, %ymm6, %ymm1

    /* ---- L2: (0,2) (1,3) ; (4,6) (5,7) ----
       partner = swap 128-bit halves (involution)
       upper ends are lanes 2,3 -> K = 0b1100 = 0xC                 */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm3

    vpcmpgtq  %ymm2, %ymm0, %ymm4
    vpcmpgtq  %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7
    vblendpd  $0xC, %ymm7, %ymm6, %ymm0

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0xC, %ymm7, %ymm6, %ymm1

    /* ---- L3: (1,2) ; (5,6) ----
       partner = vpermq [0,2,1,3] = imm 0xD8 (involution, fixes 0,3)
       upper end is lane 2 -> K = 0b0100 = 0x4                      */
    vpermq    $0xD8, %ymm0, %ymm2
    vpermq    $0xD8, %ymm1, %ymm3

    vpcmpgtq  %ymm2, %ymm0, %ymm4
    vpcmpgtq  %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm0

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm1
    /* now a0<=a1<=a2<=a3 and a4<=a5<=a6<=a7 */

    /* ---- L4: (0,4) (1,5) (2,6) (3,7) ----
       ymm0 gets elementwise min, ymm1 gets elementwise max          */
    vpcmpgtq  %ymm1, %ymm0, %ymm4           /* lo > hi */
    vblendvpd %ymm4, %ymm1, %ymm0, %ymm2    /* min */
    vblendvpd %ymm4, %ymm0, %ymm1, %ymm3    /* max */
    vmovdqa   %ymm2, %ymm0
    vmovdqa   %ymm3, %ymm1

    /* ---- L5: (2,4) (3,5) ----
       ymm0 lanes 2,3 (= a2,a3) vs ymm1 lanes 0,1 (= a4,a5).
       Work on the 128-bit pieces directly.                         */
    vextractf128 $0x1, %ymm0, %xmm4         /* a2 a3 */
    /* xmm1 low half already holds a4 a5 */
    vpcmpgtq  %xmm1, %xmm4, %xmm6           /* a2>a4 , a3>a5 */
    vblendvpd %xmm6, %xmm1, %xmm4, %xmm2    /* min -> lanes 2,3 */
    vblendvpd %xmm6, %xmm4, %xmm1, %xmm3    /* max -> lanes 4,5 */
    vinsertf128 $0x1, %xmm2, %ymm0, %ymm0   /* a0 a1 min min */
    vinsertf128 $0x0, %xmm3, %ymm1, %ymm1   /* max max a6 a7 */

    /* ---- L6a: (3,4) : ymm0 lane3 vs ymm1 lane0 ----
       Compute BOTH broadcasts before modifying either register.    */
    vpermq    $0xFF, %ymm0, %ymm2           /* a3 a3 a3 a3 */
    vpermq    $0x00, %ymm1, %ymm3           /* a4 a4 a4 a4 */

    /* lane 3 of ymm0 <- min(a3,a4) */
    vpcmpgtq  %ymm3, %ymm0, %ymm4           /* lane3: a3 > a4 */
    vblendvpd %ymm4, %ymm3, %ymm0, %ymm6    /* lane3 = min(a3,a4) */
    vblendpd  $0x8, %ymm6, %ymm0, %ymm0

    /* lane 0 of ymm1 <- max(a3,a4) */
    vpcmpgtq  %ymm1, %ymm2, %ymm5           /* lane0: a3 > a4 */
    vblendvpd %ymm5, %ymm2, %ymm1, %ymm7    /* lane0 = max(a3,a4) */
    vblendpd  $0x1, %ymm7, %ymm1, %ymm1

    /* ---- L6b: (1,2) in ymm0 ; (5,6) in ymm1 ----
       same form as L3                                              */
    vpermq    $0xD8, %ymm0, %ymm2
    vpermq    $0xD8, %ymm1, %ymm3

    vpcmpgtq  %ymm2, %ymm0, %ymm4
    vpcmpgtq  %ymm3, %ymm1, %ymm5

    vblendvpd %ymm4, %ymm2, %ymm0, %ymm6
    vblendvpd %ymm4, %ymm0, %ymm2, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm0

    vblendvpd %ymm5, %ymm3, %ymm1, %ymm6
    vblendvpd %ymm5, %ymm1, %ymm3, %ymm7
    vblendpd  $0x4, %ymm7, %ymm6, %ymm1

    vmovdqu   %ymm0, (%rsi)
    vmovdqu   %ymm1, 32(%rsi)

    addq      $64, %rsi
    decq      %rdi
    jnz       .Lloop

    vzeroupper
.Ldone:
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
