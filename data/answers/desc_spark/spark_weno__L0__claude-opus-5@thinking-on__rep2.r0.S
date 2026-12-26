/* spark_weno: AVX2 WENO reconstruction, bit-exact with the reference C.
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 * n->rdi, q->rsi, flat->rdx, qm->rcx, qp->r8, smalldens->xmm0, smallpres->xmm1
 *
 * Vectorized over the variable index v (4 doubles per ymm):
 *   group A = v0..v3 (cell base + 0), group B = v3..v6 (cell base + 3).
 *
 * Register usage inside a group:
 *   ymm0..ymm4  s0..s4
 *   ymm5..ymm7  b1,b2,b3
 *   ymm8..ymm11 temporaries
 *   ymm12       constant 1.0
 *   ymm13       up      (also scratch while being produced)
 *   ymm14       um      (also scratch while being produced)
 *   ymm15       f (broadcast flat[i])
 */

    .text

/* ---- one reconstruction (either "up" or "um") ----------------------------
 * w1c/w3c : weights for b1 / b3 (b2 always 0.6)
 * p*,q*,r*: polynomial coefficients for (s0,s1,s2), (s1,s2,s3), (s2,s3,s4)
 * dst     : number of the destination ymm register (13 or 14)
 */
.macro RECON w1c, w3c, p0, p1, p2, q0, q1, q2, r0, r1, r2, dst
    vmulpd  \w1c(%rip), %ymm5, %ymm8        /* a1 */
    vmulpd  C06(%rip), %ymm6, %ymm9         /* a2 */
    vmulpd  \w3c(%rip), %ymm7, %ymm10       /* a3 */
    vaddpd  %ymm9, %ymm8, %ymm11            /* a1+a2 */
    vaddpd  %ymm10, %ymm11, %ymm11          /* (a1+a2)+a3 */
    vdivpd  %ymm11, %ymm12, %ymm11          /* inv = 1.0/sum */
    vmulpd  %ymm11, %ymm8, %ymm8            /* inv*a1 */
    vmulpd  %ymm11, %ymm9, %ymm9            /* inv*a2 */
    vmulpd  %ymm11, %ymm10, %ymm10          /* inv*a3 */
    /* P1 = p0*s0 + p1*s1 + p2*s2 */
    vmulpd  \p0(%rip), %ymm0, %ymm11
    vmulpd  \p1(%rip), %ymm1, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  \p2(%rip), %ymm2, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm8, %ymm8            /* term1 */
    /* P2 = q0*s1 + q1*s2 + q2*s3 */
    vmulpd  \q0(%rip), %ymm1, %ymm11
    vmulpd  \q1(%rip), %ymm2, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  \q2(%rip), %ymm3, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm9, %ymm9            /* term2 */
    vaddpd  %ymm9, %ymm8, %ymm8             /* term1+term2 */
    /* P3 = r0*s2 + r1*s3 + r2*s4 */
    vmulpd  \r0(%rip), %ymm2, %ymm11
    vmulpd  \r1(%rip), %ymm3, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  \r2(%rip), %ymm4, %ymm\dst
    vaddpd  %ymm\dst, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm10, %ymm10          /* term3 */
    vaddpd  %ymm10, %ymm8, %ymm8            /* raw value */
    /* flattening: f*val + (1.0-f)*s2 */
    vmulpd  %ymm15, %ymm8, %ymm8
    vsubpd  %ymm15, %ymm12, %ymm11
    vmulpd  %ymm2, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm8, %ymm\dst
.endm

/* ---- one group of 4 variables -------------------------------------------
 * off   : byte offset of the group inside a cell (0 or 24)
 * bmask : blend mask selecting the lane that gets a floor (1 or 2)
 * sofs  : red-zone offset of the floor value (-8 = smalldens, -16 = smallpres)
 */
.macro WGROUP off, bmask, sofs
    vmovupd \off+0(%r9), %ymm0              /* s0 = Q(i-2) */
    vmovupd \off+56(%r9), %ymm1             /* s1 = Q(i-1) */
    vmovupd \off+112(%r9), %ymm2            /* s2 = Q(i)   */
    vmovupd \off+168(%r9), %ymm3            /* s3 = Q(i+1) */
    vmovupd \off+224(%r9), %ymm4            /* s4 = Q(i+2) */

    /* b1: t = s0-2*s1+s2 ; u = s0-4*s1+3*s2 */
    vmulpd  C2(%rip), %ymm1, %ymm8
    vsubpd  %ymm8, %ymm0, %ymm8
    vaddpd  %ymm2, %ymm8, %ymm8
    vmulpd  C4(%rip), %ymm1, %ymm9
    vsubpd  %ymm9, %ymm0, %ymm9
    vmulpd  C3(%rip), %ymm2, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm5

    /* b2: t = s1-2*s2+s3 ; u = s1-s3 */
    vmulpd  C2(%rip), %ymm2, %ymm8
    vsubpd  %ymm8, %ymm1, %ymm8
    vaddpd  %ymm3, %ymm8, %ymm8
    vsubpd  %ymm3, %ymm1, %ymm9
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm6

    /* b3: t = s2-2*s3+s4 ; u = 3*s2-4*s3+s4 */
    vmulpd  C2(%rip), %ymm3, %ymm8
    vsubpd  %ymm8, %ymm2, %ymm8
    vaddpd  %ymm4, %ymm8, %ymm8
    vmulpd  C3(%rip), %ymm2, %ymm9
    vmulpd  C4(%rip), %ymm3, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C025(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm7

    /* tau = |b1-b3| ; bk = 1.0 + tau/(bk+1e-36) */
    vsubpd  %ymm7, %ymm5, %ymm8
    vandpd  CABS(%rip), %ymm8, %ymm8
    vaddpd  CEPS(%rip), %ymm5, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm12, %ymm9, %ymm5
    vaddpd  CEPS(%rip), %ymm6, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm12, %ymm9, %ymm6
    vaddpd  CEPS(%rip), %ymm7, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  %ymm12, %ymm9, %ymm7

    /* up -> ymm13 */
    RECON C01, C03, C26, CM76, C116, CM16, C56, C26, C26, C56, CM16, 13
    /* um -> ymm14 */
    RECON C03, C01, CM16, C56, C26, C26, C56, CM16, C116, CM76, C26, 14

    /* if ((up-s2)*(s2-um) <= 0) { up = s2; um = s2; } */
    vsubpd  %ymm2, %ymm13, %ymm8
    vsubpd  %ymm14, %ymm2, %ymm9
    vmulpd  %ymm9, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vcmppd  $0x12, %ymm9, %ymm8, %ymm8      /* LE_OQ: false for NaN */
    vblendvpd %ymm8, %ymm2, %ymm13, %ymm13
    vblendvpd %ymm8, %ymm2, %ymm14, %ymm14

    /* floor on one lane (DENS for group A, PRES for group B) */
    vbroadcastsd \sofs(%rsp), %ymm9
    vmaxpd  %ymm13, %ymm9, %ymm10           /* NaN -> keeps value */
    vblendpd $\bmask, %ymm10, %ymm13, %ymm13
    vmaxpd  %ymm14, %ymm9, %ymm10
    vblendpd $\bmask, %ymm10, %ymm14, %ymm14

    vmovupd %ymm13, \off(%r8)               /* qp */
    vmovupd %ymm14, \off(%rcx)              /* qm */
.endm

    .globl  spark_weno
    .type   spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    /* keep the two floors in the red zone for cheap broadcasts */
    vmovsd  %xmm0, -8(%rsp)
    vmovsd  %xmm1, -16(%rsp)

    vmovapd CONE(%rip), %ymm12              /* 1.0 */
    movq    %rsi, %r9                       /* q + 56*i  (cell i-2 base) */

    .p2align 4
.Lloop:
    vbroadcastsd (%rdx), %ymm15             /* f = flat[i] */
    WGROUP  0, 1, -8                        /* v0..v3, DENS floor in lane 0 */
    WGROUP  24, 2, -16                      /* v3..v6, PRES floor in lane 1 */

    addq    $56, %r9
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jne     .Lloop

    vzeroupper
.Lret:
    ret
    .size   spark_weno, .-spark_weno

/* ---- exact double bit patterns ---- */
    .section .rodata
    .align 32
C2:    .quad 0x4000000000000000, 0x4000000000000000
       .quad 0x4000000000000000, 0x4000000000000000   /* 2.0 */
C3:    .quad 0x4008000000000000, 0x4008000000000000
       .quad 0x4008000000000000, 0x4008000000000000   /* 3.0 */
C4:    .quad 0x4010000000000000, 0x4010000000000000
       .quad 0x4010000000000000, 0x4010000000000000   /* 4.0 */
C1312: .quad 0x3FF1555555555555, 0x3FF1555555555555
       .quad 0x3FF1555555555555, 0x3FF1555555555555   /* 13.0/12.0 */
C025:  .quad 0x3FD0000000000000, 0x3FD0000000000000
       .quad 0x3FD0000000000000, 0x3FD0000000000000   /* 0.25 */
CEPS:  .quad 0x38754484932D2E72, 0x38754484932D2E72
       .quad 0x38754484932D2E72, 0x38754484932D2E72   /* 1e-36 */
C01:   .quad 0x3FB999999999999A, 0x3FB999999999999A
       .quad 0x3FB999999999999A, 0x3FB999999999999A   /* 0.1 */
C06:   .quad 0x3FE3333333333333, 0x3FE3333333333333
       .quad 0x3FE3333333333333, 0x3FE3333333333333   /* 0.6 */
C03:   .quad 0x3FD3333333333333, 0x3FD3333333333333
       .quad 0x3FD3333333333333, 0x3FD3333333333333   /* 0.3 */
C26:   .quad 0x3FD5555555555555, 0x3FD5555555555555
       .quad 0x3FD5555555555555, 0x3FD5555555555555   /* 2.0/6.0 */
CM76:  .quad 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
       .quad 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB   /* -7.0/6.0 */
C116:  .quad 0x3FFD555555555555, 0x3FFD555555555555
       .quad 0x3FFD555555555555, 0x3FFD555555555555   /* 11.0/6.0 */
CM16:  .quad 0xBFC5555555555555, 0xBFC5555555555555
       .quad 0xBFC5555555555555, 0xBFC5555555555555   /* -1.0/6.0 */
C56:   .quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
       .quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB   /* 5.0/6.0 */
CONE:  .quad 0x3FF0000000000000, 0x3FF0000000000000
       .quad 0x3FF0000000000000, 0x3FF0000000000000   /* 1.0 */
CABS:  .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
       .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF   /* fabs mask */

    .section .note.GNU-stack,"",@progbits
