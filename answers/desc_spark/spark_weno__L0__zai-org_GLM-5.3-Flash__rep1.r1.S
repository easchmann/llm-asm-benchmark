/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres, double *qm, double *qp)
 *
 * args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *       rcx=qm, r8=qp   (System V ABI)
 *
 * Per cell, the 7 variables are processed in two 4-lane groups:
 *   group A: variables 0..3 (density lane = lane 0, smalldens floor)
 *   group B: variables 4..6 (pressure lane = lane 0 of group B, smallpres floor)
 * Variable v of cell j lives at byte q + 56*(j+2) + 8*v.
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
 *   g = 0 : variables 0..3, ymm s4 load, full ymm stores, smalldens (%xmm0)
 *   g = 1 : variables 4..6, scalar loads for s4 (last cell: stays inside q),
 *           split stores (last cell: stay inside qp/qm), smallpres (%xmm1)
 * inputs: ymm0=s0 ymm1=s1 ymm2=s2 ymm3=s3 ymm4=s4
 * outputs: ymm5 = up, ymm8 = um
 */
.macro WGROUP g
    /* ---- load s0..s4 (cells i-2 .. i+2, offsets relative to cell i-2) ---- */
    vmovupd  0(%r10), %ymm0
    vmovupd  56(%r10), %ymm1
    vmovupd  112(%r10), %ymm2
    vmovupd  168(%r10), %ymm3
.if \g
    vmovsd   256(%r10), %xmm4           /* v4 */
    vmovhpd  264(%r10), %xmm4, %xmm4    /* v5 */
    vmovhpd  272(%r10), %xmm4, %xmm4    /* v6 (lane 3 stale/unused) */
.else
    vmovupd  224(%r10), %ymm4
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
    vandpd   .Labsm(%rip), %ymm8, %ymm8 /* tau */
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
    vmulpd   .Lt6v(%rip), %ymm0, %ymm14
    vmulpd   .Ln76v(%rip), %ymm1, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Le6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm11, %ymm11
    vmulpd   .Lo6v(%rip), %ymm1, %ymm14
    vmulpd   .Lf6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm12, %ymm12
    vaddpd   %ymm12, %ymm11, %ymm11
    vmulpd   .Lt6v(%rip), %ymm2, %ymm14
    vmulpd   .Lf6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lo6v(%rip), %ymm4, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm8, %ymm8
    vaddpd   %ymm8, %ymm11, %ymm5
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
    vdivpd   %ymm14, %ymm8, %ymm14          /* inv */
    vmulpd   %ymm14, %ymm11, %ymm11
    vmulpd   %ymm14, %ymm12, %ymm12
    vmulpd   %ymm14, %ymm13, %ymm13
    vmulpd   .Lo6v(%rip), %ymm0, %ymm14
    vmulpd   .Lf6v(%rip), %ymm1, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm11, %ymm11
    vmulpd   .Lt6v(%rip), %ymm1, %ymm14
    vmulpd   .Lf6v(%rip), %ymm2, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lo6v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm12, %ymm12
    vaddpd   %ymm12, %ymm11, %ymm11
    vmulpd   .Le6v(%rip), %ymm2, %ymm14
    vmulpd   .Ln76v(%rip), %ymm3, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   .Lt6v(%rip), %ymm4, %ymm15
    vaddpd   %ymm15, %ymm14, %ymm14
    vmulpd   %ymm14, %ymm13, %ymm13
    vaddpd   %ymm13, %ymm11, %ymm8
    vmulpd   %ymm6, %ymm8, %ymm8            /* f*um */
    vmovupd  .Lonesv(%rip), %ymm14
    vsubpd   %ymm6, %ymm14, %ymm14          /* 1-f */
    vmulpd   %ymm2, %ymm14, %ymm14
    vaddpd   %ymm14, %ymm8, %ymm8           /* um */

    /* ---- monotonicity filter: if (up-s2)*(s2-um) <= 0 -> both = s2 ---- */
    vsubpd   %ymm2, %ymm5, %ymm12
    vsubpd   %ymm8, %ymm2, %ymm13
    vmulpd   %ymm13, %ymm12, %ymm12
    vcmppd   $2, .Lzero(%rip), %ymm12, %ymm13   /* prod <= 0 */
    vblendvpd %ymm5, %ymm2, %ymm13, %ymm5
    vblendvpd %ymm8, %ymm2, %ymm13, %ymm8

    /* ---- floors (lane 0 only) ---- */
.if \g
    vbroadcastsd %xmm1, %ymm6                /* smallpres */
.else
    vbroadcastsd %xmm0, %ymm6                /* smalldens */
.endif
    vmovupd  .Llane0(%rip), %ymm15
    vmaxpd   %ymm6, %ymm5, %ymm12
    vblendvpd %ymm5, %ymm12, %ymm15, %ymm5
    vmaxpd   %ymm6, %ymm8, %ymm12
    vblendvpd %ymm8, %ymm12, %ymm15, %ymm8

    /* ---- store (q_offset 0 for group A, 32 for group B) ---- */
.if \g
    vmovups  %xmm5, 32(%r8)                  /* v4,v5 */
    vextractf128 $1, %ymm5, %xmm12
    vmovsd   %xmm12, 48(%r8)                 /* v6 */
    vmovups  %xmm8, 32(%rcx)
    vextractf128 $1, %ymm8, %xmm12
    vmovsd   %xmm12, 48(%rcx)
.else
    vmovupd  %ymm5, 0(%r8)                   /* v0..v3 */
    vmovupd  %ymm8, 0(%rcx)
.endif
.endm

spark_weno:
    mov     %rsi, %r10          /* q + 56*i */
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
.Lsingle:                       /* last cell i = n-1 (in-bounds loads/stores) */
    WGROUP 0
    WGROUP 1
    vzeroupper
    ret

    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits
