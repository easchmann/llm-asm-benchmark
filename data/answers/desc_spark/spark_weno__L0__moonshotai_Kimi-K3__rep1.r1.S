/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres, double *qm, double *qp)
 *
 * System V ABI mapping:
 *   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
 *   xmm0 = smalldens, xmm1 = smallpres
 *
 * Strategy: for each cell i, the stencil values of variable v are at
 * q[7*(i+k)+v], k=0..4.  The 7 variables are contiguous, so we process them
 * with two overlapping 4-wide AVX vectors: lanes v=0..3 and lanes v=3..6
 * (offset +24 bytes).  Variable 3 (VELZ) is computed twice with bitwise
 * identical results; the second store simply overwrites it.
 * DENS (=0) only lives in lane 0 of the first vector and PRES (=4) only in
 * lane 1 of the second, so the density/pressure clamps can be applied with
 * vmaxpd against a threshold vector whose other lanes are -infinity.
 * q, flat, qm, qp do not overlap, so plain unaligned vector loads/stores are
 * safe.  This is a leaf function, so the 128-byte red zone holds the two
 * threshold vectors.  xmm0/xmm1 are never written.  ymm2..ymm6 and ymm7 (f)
 * survive the macro, so f only needs one broadcast per cell.
 */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

/*
 * WENO core, applied to 4 packed variables at once.
 *   Inputs : ymm2 = S0, ymm3 = S1, ymm4 = S2, ymm5 = S3, ymm6 = S4, ymm7 = f
 *   Outputs: ymm14 = up (flattened + limited), ymm8 = um (flattened + limited)
 *   Clobbers: ymm9, ymm10, ymm11, ymm12, ymm13, ymm15
 */
.macro WENO_CORE
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vaddpd  %ymm3, %ymm3, %ymm9           /* 2*s1 */
    vsubpd  %ymm9, %ymm2, %ymm9           /* s0-2*s1 */
    vaddpd  %ymm4, %ymm9, %ymm9           /* t */
    vmulpd  %ymm9, %ymm9, %ymm9           /* t*t */
    vaddpd  %ymm3, %ymm3, %ymm10          /* 2*s1 */
    vaddpd  %ymm10, %ymm10, %ymm10        /* 4*s1 */
    vsubpd  %ymm10, %ymm2, %ymm10         /* s0-4*s1 */
    vaddpd  %ymm4, %ymm4, %ymm11          /* 2*s2 */
    vaddpd  %ymm4, %ymm11, %ymm11         /* 3*s2 */
    vaddpd  %ymm11, %ymm10, %ymm10        /* u */
    vmulpd  %ymm10, %ymm10, %ymm10        /* u*u */
    vmulpd  .LC13_12(%rip), %ymm9, %ymm9
    vmulpd  .LC0_25(%rip), %ymm10, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm8          /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vaddpd  %ymm4, %ymm4, %ymm9           /* 2*s2 */
    vsubpd  %ymm9, %ymm3, %ymm9           /* s1-2*s2 */
    vaddpd  %ymm5, %ymm9, %ymm9           /* t */
    vmulpd  %ymm9, %ymm9, %ymm9
    vsubpd  %ymm5, %ymm3, %ymm10          /* u */
    vmulpd  %ymm10, %ymm10, %ymm10
    vmulpd  .LC13_12(%rip), %ymm9, %ymm9
    vmulpd  .LC0_25(%rip), %ymm10, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9          /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vaddpd  %ymm5, %ymm5, %ymm10          /* 2*s3 */
    vsubpd  %ymm10, %ymm4, %ymm10         /* s2-2*s3 */
    vaddpd  %ymm6, %ymm10, %ymm10         /* t */
    vmulpd  %ymm10, %ymm10, %ymm10
    vaddpd  %ymm4, %ymm4, %ymm11          /* 2*s2 */
    vaddpd  %ymm4, %ymm11, %ymm11         /* 3*s2 */
    vaddpd  %ymm5, %ymm5, %ymm12          /* 2*s3 */
    vaddpd  %ymm12, %ymm12, %ymm12        /* 4*s3 */
    vsubpd  %ymm12, %ymm11, %ymm11        /* 3*s2-4*s3 */
    vaddpd  %ymm6, %ymm11, %ymm11         /* u */
    vmulpd  %ymm11, %ymm11, %ymm11
    vmulpd  .LC13_12(%rip), %ymm10, %ymm10
    vmulpd  .LC0_25(%rip), %ymm11, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10        /* b3 */

    /* tau = |b1 - b3| */
    vsubpd  %ymm10, %ymm8, %ymm11
    vandpd  .LCABS(%rip), %ymm11, %ymm11

    /* b_i = 1 + tau/(b_i + 1e-36) */
    vaddpd  .LCEPS(%rip), %ymm8, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm8   /* b1' */
    vaddpd  .LCEPS(%rip), %ymm9, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm9   /* b2' */
    vaddpd  .LCEPS(%rip), %ymm10, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm10  /* b3' */

    /* normalized um weights (0.3, 0.6, 0.1) -> ymm11, ymm12, ymm13 */
    vmulpd  .LC03(%rip), %ymm8, %ymm11
    vmulpd  .LC06(%rip), %ymm9, %ymm12
    vmulpd  .LC01(%rip), %ymm10, %ymm13
    vaddpd  %ymm12, %ymm11, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14        /* a1+a2+a3 */
    vmovupd .LCONE(%rip), %ymm15
    vdivpd  %ymm14, %ymm15, %ymm14        /* inv */
    vmulpd  %ymm14, %ymm11, %ymm11        /* w1m */
    vmulpd  %ymm14, %ymm12, %ymm12        /* w2m */
    vmulpd  %ymm14, %ymm13, %ymm13        /* w3m */

    /* normalized up weights (0.1, 0.6, 0.3) -> ymm8, ymm9, ymm10 */
    vmulpd  .LC01(%rip), %ymm8, %ymm8
    vmulpd  .LC06(%rip), %ymm9, %ymm9
    vmulpd  .LC03(%rip), %ymm10, %ymm10
    vaddpd  %ymm9, %ymm8, %ymm14
    vaddpd  %ymm10, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm15, %ymm14        /* inv (ymm15 still 1.0) */
    vmulpd  %ymm14, %ymm8, %ymm8          /* w1p */
    vmulpd  %ymm14, %ymm9, %ymm9          /* w2p */
    vmulpd  %ymm14, %ymm10, %ymm10        /* w3p */

    /* p0 = 2/6*s0 - 7/6*s1 + 11/6*s2 */
    vmulpd  .LC2_6(%rip), %ymm2, %ymm14
    vmulpd  .LCM7_6(%rip), %ymm3, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vmulpd  .LC11_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vmulpd  %ymm8, %ymm14, %ymm14         /* term1 */

    /* p1 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    vmulpd  .LCM1_6(%rip), %ymm3, %ymm8
    vmulpd  .LC5_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  .LC2_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm8, %ymm8           /* term2 */

    /* p2 = 2/6*s2 + 5/6*s3 - 1/6*s4 */
    vmulpd  .LC2_6(%rip), %ymm4, %ymm9
    vmulpd  .LC5_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  .LCM1_6(%rip), %ymm6, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  %ymm10, %ymm9, %ymm9          /* term3 */

    vaddpd  %ymm8, %ymm14, %ymm14
    vaddpd  %ymm9, %ymm14, %ymm14         /* up (raw) */

    /* q0 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    vmulpd  .LCM1_6(%rip), %ymm2, %ymm8
    vmulpd  .LC5_6(%rip), %ymm3, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  .LC2_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  %ymm11, %ymm8, %ymm8          /* term1 */

    /* q1 = 2/6*s1 + 5/6*s2 - 1/6*s3 */
    vmulpd  .LC2_6(%rip), %ymm3, %ymm9
    vmulpd  .LC5_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  .LCM1_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  %ymm12, %ymm9, %ymm9          /* term2 */

    /* q2 = 11/6*s2 - 7/6*s3 + 2/6*s4 */
    vmulpd  .LC11_6(%rip), %ymm4, %ymm10
    vmulpd  .LCM7_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm10, %ymm10
    vmulpd  .LC2_6(%rip), %ymm6, %ymm15
    vaddpd  %ymm15, %ymm10, %ymm10
    vmulpd  %ymm13, %ymm10, %ymm10        /* term3 */

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8          /* um (raw) */

    /* flattening: out = f*out + (1-f)*s2 */
    vmovupd .LCONE(%rip), %ymm15
    vsubpd  %ymm7, %ymm15, %ymm15         /* 1 - f */
    vmulpd  %ymm7, %ymm14, %ymm14         /* f*up */
    vmulpd  %ymm4, %ymm15, %ymm9          /* (1-f)*s2 */
    vaddpd  %ymm9, %ymm14, %ymm14         /* up */
    vmulpd  %ymm7, %ymm8, %ymm8           /* f*um */
    vmulpd  %ymm4, %ymm15, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8           /* um */

    /* limiter: if (up-s2)*(s2-um) <= 0 then up = um = s2 */
    vsubpd  %ymm4, %ymm14, %ymm9          /* up - s2 */
    vsubpd  %ymm8, %ymm4, %ymm10          /* s2 - um */
    vmulpd  %ymm10, %ymm9, %ymm9          /* product */
    vxorpd  %ymm10, %ymm10, %ymm10
    vcmppd  $0x12, %ymm10, %ymm9, %ymm10  /* mask = product <= 0 (LE_OQ) */
    vblendvpd %ymm10, %ymm4, %ymm14, %ymm14
    vblendvpd %ymm10, %ymm4, %ymm8, %ymm8
.endm

spark_weno:
    /* Build clamp threshold vectors in the red zone (leaf function). */
    vmovupd    .LCNEGINF(%rip), %ymm10
    vbroadcastsd %xmm0, %ymm11
    vblendpd   $0x1, %ymm11, %ymm10, %ymm9  /* [smalldens, -inf, -inf, -inf] */
    vmovupd    %ymm9, -64(%rsp)
    vbroadcastsd %xmm1, %ymm11
    vblendpd   $0x2, %ymm11, %ymm10, %ymm9  /* [-inf, smallpres, -inf, -inf] */
    vmovupd    %ymm9, -32(%rsp)

    xorl    %eax, %eax        /* rax = 56*i : byte offset of cell i in q/qm/qp */
    xorl    %r9d, %r9d        /* r9  = i */
.Lcell_loop:
    /* ---- variables v = 0..3 (DENS, VELX, VELY, VELZ) ---- */
    vmovupd      (%rsi,%rax), %ymm2         /* S0 = Q(i-2,v) */
    vmovupd    56(%rsi,%rax), %ymm3         /* S1 = Q(i-1,v) */
    vmovupd   112(%rsi,%rax), %ymm4         /* S2 = Q(i,  v) */
    vmovupd   168(%rsi,%rax), %ymm5         /* S3 = Q(i+1,v) */
    vmovupd   224(%rsi,%rax), %ymm6         /* S4 = Q(i+2,v) */
    vbroadcastsd (%rdx,%r9,8), %ymm7        /* f  = flat[i] */
    WENO_CORE
    vmovupd   -64(%rsp), %ymm9              /* clamp DENS (lane 0) */
    vmaxpd    %ymm14, %ymm9, %ymm14         /* x = (x < t) ? t : x */
    vmaxpd    %ymm8,  %ymm9, %ymm8
    vmovupd   %ymm14,   (%r8,%rax)          /* qp[7i+0..3] */
    vmovupd   %ymm8,    (%rcx,%rax)         /* qm[7i+0..3] */

    /* ---- variables v = 3..6 (VELZ, PRES, GAMC, RHOE), ymm7 = f kept ---- */
    vmovupd    24(%rsi,%rax), %ymm2
    vmovupd    80(%rsi,%rax), %ymm3
    vmovupd   136(%rsi,%rax), %ymm4
    vmovupd   192(%rsi,%rax), %ymm5
    vmovupd   248(%rsi,%rax), %ymm6
    WENO_CORE
    vmovupd   -32(%rsp), %ymm9              /* clamp PRES (lane 1) */
    vmaxpd    %ymm14, %ymm9, %ymm14
    vmaxpd    %ymm8,  %ymm9, %ymm8
    vmovupd   %ymm14, 24(%r8,%rax)          /* qp[7i+3..6] */
    vmovupd   %ymm8,  24(%rcx,%rax)         /* qm[7i+3..6] */

    addq    $1,  %r9
    addq    $56, %rax
    cmpq    %r9, %rdi
    jne     .Lcell_loop

    vzeroupper
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .p2align 5
.LC13_12:
    .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
.LC0_25:
    .double 0.25, 0.25, 0.25, 0.25
.LCEPS:
    .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
.LCONE:
    .double 1.0, 1.0, 1.0, 1.0
.LC01:
    .double 0.1, 0.1, 0.1, 0.1
.LC03:
    .double 0.3, 0.3, 0.3, 0.3
.LC06:
    .double 0.6, 0.6, 0.6, 0.6
.LC2_6:
    .double 0.33333333333333331, 0.33333333333333331, 0.33333333333333331, 0.33333333333333331
.LC5_6:
    .double 0.83333333333333337, 0.83333333333333337, 0.83333333333333337, 0.83333333333333337
.LC11_6:
    .double 1.8333333333333333, 1.8333333333333333, 1.8333333333333333, 1.8333333333333333
.LCM1_6:
    .double -0.16666666666666666, -0.16666666666666666, -0.16666666666666666, -0.16666666666666666
.LCM7_6:
    .double -1.1666666666666667, -1.1666666666666667, -1.1666666666666667, -1.1666666666666667
.LCABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
.LCNEGINF:
    .quad 0xfff0000000000000, 0xfff0000000000000, 0xfff0000000000000, 0xfff0000000000000

    .section .note.GNU-stack,"",@progbits
