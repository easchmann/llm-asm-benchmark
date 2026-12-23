```asm
/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres, double *qm, double *qp)
 *
 * System V ABI mapping:
 *   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
 *   xmm0 = smalldens, xmm1 = smallpres
 *
 * Strategy: for each cell i, the 7 variables are contiguous in memory, and the
 * five stencil values for variable v sit at q[7*(i+k)+v], k=0..4.  We process
 * the 7 variables with two overlapping 4-wide vectors: lanes 0-3 (v=0..3) and
 * lanes 0-3 again at offset 3 (v=3..6).  Variable 3 is computed twice with
 * identical results and the second store simply overwrites it.
 * q, flat, qm, qp do not overlap, so plain unaligned vector loads/stores are OK.
 * xmm0/xmm1 (smalldens/smallpres) are preserved across the whole loop.
 */

    .text
    .globl spark_weno
    .type  spark_weno, @function

/*
 * WENO core, applied to 4 packed variables at once.
 *   Inputs : ymm2 = S0, ymm3 = S1, ymm4 = S2, ymm5 = S3, ymm6 = S4, ymm7 = f
 *   Outputs: ymm14 = up (limited), ymm8 = um (limited)
 *   Clobbers: ymm9, ymm10, ymm11, ymm12, ymm13, ymm15
 */
.macro WENO_CORE
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    vaddpd  %ymm3, %ymm3, %ymm9          /* 2*s1 */
    vsubpd  %ymm9, %ymm2, %ymm9          /* s0-2*s1 */
    vaddpd  %ymm4, %ymm9, %ymm9          /* t */
    vmulpd  %ymm9, %ymm9, %ymm9          /* t*t */
    vaddpd  %ymm3, %ymm3, %ymm10         /* 2*s1 */
    vaddpd  %ymm10, %ymm10, %ymm10       /* 4*s1 */
    vsubpd  %ymm10, %ymm2, %ymm11        /* s0-4*s1 */
    vaddpd  %ymm4, %ymm4, %ymm10         /* 2*s2 */
    vaddpd  %ymm4, %ymm10, %ymm10        /* 3*s2 */
    vaddpd  %ymm10, %ymm11, %ymm11       /* u */
    vmulpd  %ymm11, %ymm11, %ymm11       /* u*u */
    vmulpd  .LC13_12(%rip), %ymm9, %ymm9
    vmulpd  .LC0_25(%rip), %ymm11, %ymm11
    vaddpd  %ymm11, %ymm9, %ymm8         /* b1 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    vaddpd  %ymm4, %ymm4, %ymm10
    vsubpd  %ymm10, %ymm3, %ymm10        /* s1-2*s2 */
    vaddpd  %ymm5, %ymm10, %ymm10        /* t */
    vmulpd  %ymm10, %ymm10, %ymm10
    vsubpd  %ymm5, %ymm3, %ymm9          /* u */
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  .LC13_12(%rip), %ymm10, %ymm10
    vmulpd  .LC0_25(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm10, %ymm9         /* b2 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    vaddpd  %ymm5, %ymm5, %ymm11
    vsubpd  %ymm11, %ymm4, %ymm11        /* s2-2*s3 */
    vaddpd  %ymm6, %ymm11, %ymm11        /* t */
    vmulpd  %ymm11, %ymm11, %ymm11
    vaddpd  %ymm4, %ymm4, %ymm10         /* 2*s2 */
    vaddpd  %ymm4, %ymm10, %ymm10        /* 3*s2 */
    vaddpd  %ymm5, %ymm5, %ymm12         /* 2*s3 */
    vaddpd  %ymm12, %ymm12, %ymm12       /* 4*s3 */
    vsubpd  %ymm12, %ymm10, %ymm10       /* 3*s2-4*s3 */
    vaddpd  %ymm6, %ymm10, %ymm10        /* u */
    vmulpd  %ymm10, %ymm10, %ymm10
    vmulpd  .LC13_12(%rip), %ymm11, %ymm11
    vmulpd  .LC0_25(%rip), %ymm10, %ymm10
    vaddpd  %ymm10, %ymm11, %ymm10       /* b3 */

    /* tau = |b1 - b3| */
    vsubpd  %ymm10, %ymm8, %ymm11
    vandpd  .LCABS(%rip), %ymm11, %ymm11

    /* b_i = 1 + tau/(b_i + 1e-36) */
    vaddpd  .LCEPS(%rip), %ymm8, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm8
    vaddpd  .LCEPS(%rip), %ymm9, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm9
    vaddpd  .LCEPS(%rip), %ymm10, %ymm12
    vdivpd  %ymm12, %ymm11, %ymm12
    vaddpd  .LCONE(%rip), %ymm12, %ymm10

    /* normalized um weights (0.3, 0.6, 0.1) -> ymm11, ymm12, ymm13 */
    vmulpd  .LC03(%rip), %ymm8, %ymm11
    vmulpd  .LC06(%rip), %ymm9, %ymm12
    vmulpd  .LC01(%rip), %ymm10, %ymm13
    vaddpd  %ymm12, %ymm11, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14       /* sum */
    vmovupd .LCONE(%rip), %ymm15
    vdivpd  %ymm14, %ymm15, %ymm14       /* inv */
    vmulpd  %ymm14, %ymm11, %ymm11
    vmulpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm14, %ymm13, %ymm13

    /* normalized up weights (0.1, 0.6, 0.3) -> ymm8, ymm9, ymm10 */
    vmulpd  .LC01(%rip), %ymm8, %ymm8
    vmulpd  .LC06(%rip), %ymm9, %ymm9
    vmulpd  .LC03(%rip), %ymm10, %ymm10
    vaddpd  %ymm9, %ymm8, %ymm14
    vaddpd  %ymm10, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm15, %ymm14       /* inv (ymm15 still 1.0) */
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vmulpd  %ymm14, %ymm10, %ymm10

    /* up polynomials, each = term*w kept in a separate register */
    /* p0 = 2/6*s0 - 7/6*s1 + 11/6*s2 */
    vmulpd  .LC2_6(%rip), %ymm2, %ymm14
    vmulpd  .LCM7_6(%rip), %ymm3, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vmulpd  .LC11_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vmulpd  %ymm8, %ymm14, %ymm14        /* term1 */

    /* p1 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    vmulpd  .LCM1_6(%rip), %ymm3, %ymm8
    vmulpd  .LC5_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  .LC2_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm8, %ymm8          /* term2 */

    /* p2 = 2/6*s2 + 5/6*s3 - 1/6*s4 */
    vmulpd  .LC2_6(%rip), %ymm4, %ymm9
    vmulpd  .LC5_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  .LCM1_6(%rip), %ymm6, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  %ymm10, %ymm9, %ymm9         /* term3 */

    vaddpd  %ymm8, %ymm14, %ymm14
    vaddpd  %ymm9, %ymm14, %ymm14        /* up (raw) */

    /* um polynomials */
    /* q0 = -1/6*s0 + 5/6*s1 + 2/6*s2 */
    vmulpd  .LCM1_6(%rip), %ymm2, %ymm8
    vmulpd  .LC5_6(%rip), %ymm3, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  .LC2_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm8, %ymm8
    vmulpd  %ymm11, %ymm8, %ymm8         /* term1 */

    /* q1 = 2/6*s1 + 5/6*s2 - 1/6*s3 */
    vmulpd  .LC2_6(%rip), %ymm3, %ymm9
    vmulpd  .LC5_6(%rip), %ymm4, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  .LCM1_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm9, %ymm9
    vmulpd  %ymm12, %ymm9, %ymm9         /* term2 */

    /* q2 = 11/6*s2 - 7/6*s3 + 2/6*s4 */
    vmulpd  .LC11_6(%rip), %ymm4, %ymm10
    vmulpd  .LCM7_6(%rip), %ymm5, %ymm15
    vaddpd  %ymm15, %ymm10, %ymm10
    vmulpd  .LC2_6(%rip), %ymm6, %ymm15
    vaddpd  %ymm15, %ymm10, %ymm10
    vmulpd  %ymm13, %ymm10, %ymm10       /* term3 */

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8         /* um (raw) */

    /* flattening: out = f*out + (1-f)*s2 */
    vmovupd .LCONE(%rip), %ymm15
    vsubpd  %ymm7, %ymm15, %ymm15        /* 1 - f */
    vmulpd  %ymm7, %ymm14, %ymm14        /* f*up */
    vmulpd  %ymm4, %ymm15, %ymm9         /* (1-f)*s2 */
    vaddpd  %ymm9, %ymm14, %ymm14        /* up */
    vmulpd  %ymm7, %ymm8, %ymm8          /* f*um */
    vmulpd  %ymm4, %ymm15, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8          /* um */

    /* limiter: if (up-s2)*(s2-um) <= 0 then up = um = s2 */
    vsubpd  %ymm4, %ymm14, %ymm9         /* up - s2 */
    vsubpd  %ymm8, %ymm4, %ymm10         /* s2 - um */
    vmulpd  %ymm10, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm
