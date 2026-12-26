/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres, double *qm, double *qp)
 *
 * args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *       rcx=qm, r8=qp   (System V ABI)
 *
 * Per cell, the 7 variables are processed in two 4-lane groups:
 *   group A: variables 0..3 (lane 0 = density, smalldens floor)
 *   group B: variables 4..6 (lane 0 = pressure, smallpres floor)
 * Variable v of cell j lives at byte q + 56*(j+2) + 8*v.
 *
 * For group A (full 4 variables/cell), s0..s4 are straight 256-bit loads of
 * variables 0..3 of cells j = i-2 .. i+2 (relative offsets 0,56,...,224).
 *
 * For group B (only 3 variables/cell), each 256-bit load of a cell must
 * cover that cell's variables 4,5,6 in lanes 0,1,2 (lane 3 is unused):
 *   variables 4..6 of cell j are at byte offsets 32..55 of that cell, so
 *   relative to the base of cell i-2 they are at 32, 88, 144, 200, 256.
 * The last one (cell i+2) must not be read as a full 256-bit chunk (it
 * would read past the end of q), so it is assembled from 8-byte reads.
 * Lane 3 garbage is harmless: it never reaches a store and all values
 * loaded are finite doubles, so no floating-point exceptions occur.
 *
 * r10 walks q (base of cell i-2), r11 walks flat, r8/rcx walk qp/qm.
 */
    .section .rodata
    .balign 32
.Lc2v:      .double 2.0, 2.0, 2.0, 2.0
.Lc3v:      .double 3.0, 3.0, 3.0, 3.0
.Lc4v:      .double 4.0, 4.0, 4.0, 4.0
.Lc1312v:   .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333 /* 13/12 */
.Lc25v:     .double 0.25, 0.25, 0.25, 0.25
.Lepsv:     .double 1e-36, 1e-36, 1e-36, 1e-36
.Lonesv:    .double 1.0, 1.0, 1.0, 1.0
.Lc01v:     .double 0.1, 0.1, 0.1, 0.1
.Lc06v:     .double 0.6, 0.6, 0.6, 0.6
.Lc03v:     .double 0.3, 0.3, 0.3, 0.3
.Lt6v:      .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333 /*  2/6 */
.Lf6v:      .double 0.8333333333333334, 0.8333333333333334, 0.8333333333333334, 0.8333333333333334 /*  5/6 */
.Le6v:      .double 1.8333333333333333, 1.8333333333333333, 1.8333333333333333, 1.8333333333333333 /* 11/6 */
.Ln76v:     .double -1.1666666666666667, -1.1666666666666667, -1.1666666666666667, -1.1666666666666667 /* -7/6 */
.Lo6v:      .double -0.16666666666666666, -0.16666666666666666, -0.16666666666666666, -0.16666666666666666 /* -1/6 */
.Lzero:     .double 0.0, 0.0, 0.0, 0.0
.Labsm:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
.Llane0:    .quad 0xffffffffffffffff, 0, 0, 0

    .text
    .balign 16
    .globl spark_weno
    .type spark_weno, @function

/*
 * WGROUP g : one variable group of the current cell.
 *   g = 0 : variables 0..3, full ymm loads/stores, smalldens (%xmm0)
 *   g = 1 : variables 4..6 (lanes 0..2), scalar s4 assembly,
 *           split stores, smallpres (%xmm1)
 * inputs: ymm0=s0 ymm1=s1 ymm2=s2 (center) ymm3=s3 ymm4=s4
 * outputs: ymm5 = up, ymm8 = um
 *
 * vblendvpd %a, %b, %mask, %dst  ->  dst = mask ? a : b
 * (first AT&T operand is selected where the mask is set)
 */
.macro WGROUP g
    /* ---- load s0..s4 (cells i-2 .. i+2) ---- */
.if \g
    /* group B: variables 4..6 of each cell -> lanes 0..2 */
    vmovupd  32(%r10), %ymm0            /* cell i-2: v4,v5,v6 (+stray lane3) */
    vmovupd  88(%r10), %ymm1            /* cell i-1 */
    vmovupd  144(%r10), %ymm2           /* cell i   */
    vmovupd  200(%r10), %ymm3           /* cell i+1 */
    vmovsd   256(%r10), %xmm4           /* cell i+2: v4 (zero-extends to ymm) */
    vmovhpd  264(%r10), %xmm4, %xmm4    /* lane1 = v5 */
    vmovsd   272(%r10), %xmm15          /* lane0 = v6 */
    vinsertf128 $1, %xmm15, %ymm4, %ymm4 /* lane2 = v6 (lane3 = 0) */
.else
    vmovupd  0(%r10), %ymm0             /* variables 0..3 of cell i-2 */
    vmovupd  56(%r10), %ymm1
    vmovupd  112(%r10), %ymm2
    vmovupd  168(%r10), %ymm3
    vmovupd  224(%r10), %ymm4           /* variables 0..3 of cell i+2 */
.endif

    /* ---- smoothness indicators ---- */
    /* b1: t = s0-2*s1+s2 ; u = s0-4*s1+3*s2 */
    vmulpd   .Lc2v(%rip), %ymm1, %ymm8
    vsubpd   %ymm8, %ymm0, %ymm8
    vaddpd   %ymm2, %ymm8, %ymm8        /* t */
    vmulpd   .Lc4v(%rip), %ymm1, %ymm9
    vsubpd   %ymm9, %ymm0, %ymm9
    vmulpd   .Lc3v(%rip), %ymm2, %ymm10
    vaddpd   %ymm10, %ymm9, %ymm9       /* u */
    vmulpd   %ymm8, %ymm8, %ymm10
    vmulpd   .Lc1312v(%rip), %ymm10, %ymm10
    vmulpd   %ymm9, %ymm9, %ymm11
    vmulpd   .Lc25v(%rip), %ymm11, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm5      /* b1 */

    /* b2: t = s1-2*s2+s3 ; u = s1-s3 */
    vmulpd   .Lc2v(%rip), %ymm2, %ymm8
    vsubpd   %ymm8, %ymm1, %ymm8
    vaddpd   %ymm3, %ymm8, %ymm8        /* t */
    vsubpd   %ymm3, %ymm1, %ymm9        /* u */
    vmulpd   %ymm8, %ymm8, %ymm10
    vmulpd   .Lc1312v(%rip), %ymm10, %ymm10
    vmulpd   %ymm9, %ymm9, %ymm11
    vmulpd   .Lc25v(%rip), %ymm11, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm6      /* b2 */

    /* b3: t = s2-2*s3+s4 ; u = 3*s2-4*s3+s4 */
    vmulpd   .Lc2v(%rip), %ymm3, %ymm8
    vsubpd   %ymm8, %ymm2, %ymm8
    vaddpd   %ymm4, %ymm8, %ymm8        /* t */
    vmulpd   .Lc3v(%rip), %ymm2, %ymm9
    vmulpd   .Lc4v(%rip), %ymm3, %ymm10
    vsubpd   %ymm10, %ymm9, %ymm9
    vaddpd   %ymm4, %ymm9, %ymm9        /* u */
    vmulpd   %ymm8, %ymm8, %ymm10
    vmulpd   .Lc1312v(%rip), %ymm10, %ymm10
    vmulpd   %ymm9, %ymm9, %ymm11
    vmulpd   .Lc25v(%rip), %ymm11, %ymm11
    vaddpd   %ymm11, %ymm10, %ymm7      /* b3 */

    /* ---- mapped weights: b' = 1 + |b1-b3| / (b + 1e-36) ---- */
    vsubpd   %ymm7, %ymm5, %ymm8
    vandpd   .Labsm(%rip), %ymm8, %ymm8 /* tau = |b1-b3| */
    vaddpd   .Lepsv(%rip), %ymm5, %ymm9
    vdivpd   %ymm9, %ymm8, %ymm9
    vaddpd   .Lonesv(%rip), %ymm9, %ymm9    /* b1' */
    vaddpd   .Lepsv(%rip), %ymm6, %ymm10
    vdivpd   %ymm10, %ymm8, %ymm10
    vaddpd   .Lonesv(%rip), %ymm10, %ymm10  /* b2' */
    vaddpd   .Lepsv(%rip), %ymm7, %ymm11
    vdivpd   %ymm11, %ymm8, %ymm11
    vaddpd   .Lonesv(%rip), %ymm11, %ymm7   /* b3' */

    /* ---- up: weights 0.1/0.6/0.3 ---- */
    vmulpd   .Lc01v(%rip), %ymm9, %ymm11    /* a1 */
    vmulpd   .Lc06v(%rip), %ymm10, %ymm12   /* a2 */
    vmulpd   .Lc03v(%rip), %ymm7, %ymm8     /* a3 */
    vaddpd   %ymm12, %ymm11, %ymm13
    vaddpd   %ymm8, %ymm13, %ymm13
    vmovupd  .Lonesv(%rip), %ymm14
    vdivpd   %ymm13, %ymm14, %ymm13         /* inv = 1/(a1+a2+a3) */
    vmulpd   %ymm13, %ymm11, %ymm11
    vmulpd   %ymm13, %ymm12, %ymm12
    vmulpd   %ymm13, %ymm8, %ymm8
    vmulpd   .Lt6v(%rip), %ymm0, %ymm14     /* 2/6*s0 */
    vmulpd   .Ln76v(%rip), %ymm1, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Le6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm11, %ymm11         /* + inv*a1*(...) */
    vmulpd   .Lo6v(%rip), %ymm1, %ymm14
    vmulpd   .Lf6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm12, %ymm12         /* + inv*a2*(...) */
    vaddpd   %ymm12, %ymm11, %ymm11
    vmulpd   .Lt6v(%rip), %ymm2, %ymm14
    vmulpd   .Lf6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lo6v(%rip), %ymm4, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm8, %ymm8           /* + inv*a3*(...) */
    vaddpd   %ymm8, %ymm11, %ymm5           /* up */
    vbroadcastsd (%r11), %ymm6              /* f */
    vmulpd   %ymm6, %ymm5, %ymm5            /* f*up */
    vmovupd  .Lonesv(%rip), %ymm14
    vsubpd   %ymm6, %ymm14, %ymm14          /* 1-f */
    vmulpd   %ymm2, %ymm14, %ymm14
    vaddpd   %ymm14, %ymm5, %ymm5           /* up */

    /* ---- um: weights 0.3/0.6/0.1 ---- */
    vmulpd   .Lc03v(%rip), %ymm9, %ymm11    /* a1 */
    vmulpd   .Lc06v(%rip), %ymm10, %ymm12   /* a2 */
    vmulpd   .Lc01v(%rip), %ymm7, %ymm13    /* a3 */
    vaddpd   %ymm12, %ymm11, %ymm14
    vaddpd   %ymm13, %ymm14, %ymm14
    vmovupd  .Lonesv(%rip), %ymm8
    vdivpd   %ymm14, %ymm8, %ymm14          /* inv = 1/(a1+a2+a3) */
    vmulpd   %ymm14, %ymm11, %ymm11
    vmulpd   %ymm14, %ymm12, %ymm12
    vmulpd   %ymm14, %ymm13, %ymm13
    vmulpd   .Lo6v(%rip), %ymm0, %ymm14     /* -1/6*s0 */
    vmulpd   .Lf6v(%rip), %ymm1, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm11, %ymm11         /* + inv*a1*(...) */
    vmulpd   .Lt6v(%rip), %ymm1, %ymm14
    vmulpd   .Lf6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lo6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm12, %ymm12         /* + inv*a2*(...) */
    vaddpd   %ymm12, %ymm11, %ymm11
    vmulpd   .Le6v(%rip), %ymm2, %ymm14
    vmulpd   .Ln76v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm4, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm13, %ymm13         /* + inv*a3*(...) */
    vaddpd   %ymm13, %ymm11, %ymm8          /* um */
    vmulpd   %ymm6, %ymm8, %ymm8            /* f*um */
    vmovupd  .Lonesv(%rip), %ymm14
    vsubpd   %ymm6, %ymm14, %ymm14          /* 1-f */
    vmulpd   %ymm2, %ymm14, %ymm14
    vaddpd   %ymm14, %ymm8, %ymm8           /* um */

    /* ---- monotonicity filter: if (up-s2)*(s2-um) <= 0 -> both = s2 ---- */
    vsubpd   %ymm2, %ymm5, %ymm12           /* up - s2 */
    vsubpd   %ymm8, %ymm2, %ymm13           /* s2 - um */
    vmulpd   %ymm13, %ymm12, %ymm12
    vcmppd   $2, .Lzero(%rip), %ymm12, %ymm13   /* mask: prod <= 0 */
    vblendvpd %ymm2, %ymm5, %ymm13, %ymm5       /* cond ? s2 : up */
    vblendvpd %ymm2, %ymm8, %ymm13, %ymm8       /* cond ? s2 : um */

    /* ---- floors (lane 0 only) ---- */
.if \g
    vbroadcastsd %xmm1, %ymm6                /* smallpres */
.else
    vbroadcastsd %xmm0, %ymm6                /* smalldens */
.endif
    vmovupd  .Llane0(%rip), %ymm15
    vmaxpd   %ymm6, %ymm5, %ymm12
    vblendvpd %ymm12, %ymm5, %ymm15, %ymm5   /* lane0: max(floor, up) */
    vmaxpd   %ymm6, %ymm8, %ymm12
    vblendvpd %ymm12, %ymm8, %ymm15, %ymm8   /* lane0: max(floor, um) */

    /* ---- store (offsets 0 for group A, 32..48 for group B) ---- */
.if \g
    vmovups  %xmm5, 32(%r8)                  /* vars 4,5 */
    vextractf128 $1, %ymm5, %xmm12
    vmovsd   %xmm12, 48(%r8)                 /* var 6 */
    vmovups  %xmm8, 32(%rcx)
    vextractf128 $1, %ymm8, %xmm12
    vmovsd   %xmm12, 48(%rcx)
.else
    vmovupd  %ymm5, 0(%r8)                   /* vars 0..3 */
    vmovupd  %ymm8, 0(%rcx)
.endif
.endm

spark_weno:
    mov     %rsi, %r10          /* q (base of cell i-2) */
    mov     %rdx, %r11          /* flat + i */
    lea     -1(%rdi), %rax      /* n-1 */
    test    %rax, %rax
    je      .Lsingle
    mov     %rax, %rdi          /* main loop counter */
.Lmain:
    WGROUP 0                    /* variables 0..3 (density floor) */
    WGROUP 1                    /* variables 4..6 (pressure floor) */
    add     $56, %r10
    add     $8, %r11
    add     $56, %r8
    add     $56, %rcx
    dec     %rdi
    jnz     .Lmain
.Lsingle:                       /* last cell i = n-1 */
    WGROUP 0
    WGROUP 1
    vzeroupper
    ret

    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits
