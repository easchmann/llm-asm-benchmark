## sort8.S -- void sort8(long n, long *a)
##
## GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).
## rdi = n  (positive multiple of 8), rsi = a (long*, in/out)
##
## For every group of 8 consecutive elements a[8g]..a[8g+7], sorts the
## group into ascending order, in place, using an 8-element bitonic
## sorting network carried on AVX2 registers:
##
##     ymm0 = elements 0..3 ("x"), ymm1 = elements 4..7 ("y")
##
## Each compare-exchange layer is built from:
##     vpermq     -- permutation copy t of x/y
##                  (0xB1 = [1,0,3,2] for adjacent pairs; 0x4E = [2,3,0,1] for gap-2)
##     vpcmpgtq   -- per-qword signed mask of (x > t)
##     vblendvpd  -- per-lane min and max selected on that mask
##     vpblendd / vpunpcklqdq -- route min/max into their final positions
##
## Network designation: "^" comparator puts the min at the lower index,
## "v" puts the max at the lower index.
##
## Stage A (bitonic sort of the two 4-element halves):
##     L1: x (0,1)^ (2,3)v    | y (4,5)v (6,7)^
##     L2: x (0,2)^ (1,3)^    | y (4,6)v (5,7)v
##     L3: x (0,1)^ (2,3)^    | y (4,5)v (6,7)v
##   -> elements 0..3 ascending, 4..7 descending == bitonic sequence
##
## Stage B (ascending bitonic merge):
##     L4: (0,4)^ (1,5)^ (2,6)^ (3,7)^       -- lane-wise across x and y
##     L5: x (0,2)^ (1,3)^    | y (4,6)^ (5,7)^
##     L6: x (0,1)^ (2,3)^    | y (4,5)^ (6,7)^
##
## Values are only ever compared (VPCMPGTQ = true signed 64-bit compare)
## and copied/selected, never added or subtracted, so INT64_MIN,
## INT64_MAX and duplicates are all handled exactly.
## Only AVX/AVX2 instructions are used (no AVX-512, no calls).

    .text
    .p2align 4
    .globl  sort8
    .type   sort8, @function

sort8:
    /* rcx = number of groups = n / 8 (n is a positive multiple of 8) */
    mov      %rdi, %rcx
    shr      $3, %rcx
    test     %rcx, %rcx
    je       .Ldone

.Lloop:
    vmovdqu    (%rsi), %ymm0                  /* x = a[0..3]  */
    vmovdqu    32(%rsi), %ymm1                /* y = a[4..7]  */

    /* ---- Layer 1: x: (0,1)^ (2,3)v  |  y: (4,5)v (6,7)^ ---- */
    vpermq     $0xB1, %ymm0, %ymm2            /* t = [x1 x0 x3 x2] */
    vpcmpgtq   %ymm2, %ymm0, %ymm3            /* k = x > t         */
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4     /* mn = min(x, t)    */
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5     /* mx = max(x, t)    */
    vpblendd   $0x3C, %ymm5, %ymm4, %ymm0     /* x = [m01 M01 M23 m23] */

    vpermq     $0xB1, %ymm1, %ymm2            /* t = [y1 y0 y3 y2] */
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd   $0xC3, %ymm5, %ymm4, %ymm1     /* y = [M45 m45 m67 M67] */

    /* ---- Layer 2: x: (0,2)^ (1,3)^  |  y: (4,6)v (5,7)v ---- */
    vpermq     $0x4E, %ymm0, %ymm2            /* t = [x2 x3 x0 x1] */
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd   $0xF0, %ymm5, %ymm4, %ymm0     /* x = [m02 m13 M02 M13] */

    vpermq     $0x4E, %ymm1, %ymm2            /* t = [y2 y3 y0 y1] */
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd   $0xF0, %ymm4, %ymm5, %ymm1     /* y = [M46 M57 m46 m57] */

    /* ---- Layer 3: x: (0,1)^ (2,3)^  |  y: (4,5)v (6,7)v ---- */
    vpermq     $0xB1, %ymm0, %ymm2
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm0           /* x = [m01 M01 m23 M23] */

    vpermq     $0xB1, %ymm1, %ymm2
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vpunpcklqdq %ymm4, %ymm5, %ymm1           /* y = [M45 m45 M67 m67] */

    /* x now ascending over 0..3, y descending over 4..7 -> bitonic */

    /* ---- Layer 4: (0,4)^ (1,5)^ (2,6)^ (3,7)^  (lane-wise x vs y) ---- */
    vpcmpgtq   %ymm1, %ymm0, %ymm3            /* k = x > y          */
    vblendvpd  %ymm3, %ymm1, %ymm0, %ymm2     /* t = min(x, y)      */
    vblendvpd  %ymm3, %ymm0, %ymm1, %ymm1     /* y = max(x, y)      */
    vmovdqa    %ymm2, %ymm0                   /* x = min(x, y)      */

    /* ---- Layer 5: x: (0,2)^ (1,3)^  |  y: (4,6)^ (5,7)^ ---- */
    vpermq     $0x4E, %ymm0, %ymm2
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd   $0xF0, %ymm5, %ymm4, %ymm0

    vpermq     $0x4E, %ymm1, %ymm2
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd   $0xF0, %ymm5, %ymm4, %ymm1

    /* ---- Layer 6: x: (0,1)^ (2,3)^  |  y: (4,5)^ (6,7)^ ---- */
    vpermq     $0xB1, %ymm0, %ymm2
    vpcmpgtq   %ymm2, %ymm0, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd  %ymm3, %ymm0, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm0

    vpermq     $0xB1, %ymm1, %ymm2
    vpcmpgtq   %ymm2, %ymm1, %ymm3
    vblendvpd  %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd  %ymm3, %ymm1, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm1

    vmovdqu    %ymm0, (%rsi)
    vmovdqu    %ymm1, 32(%rsi)
    add        $64, %rsi
    dec        %rcx
    jne        .Lloop

.Ldone:
    vzeroupper
    ret

    .size      sort8, .-sort8
    .section   .note.GNU-stack, "", @progbits
