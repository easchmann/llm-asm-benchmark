/* spark_weno: 5th-order WENO-Z style reconstruction, AVX2 (no FMA, no AVX-512)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *  rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *  rcx = qm, r8 = qp
 *
 * The 7 variables of a cell are contiguous, so the reconstruction is
 * vectorised over the variable index: variables 0..3 in one 4-wide pass and
 * variables 3..6 in a second (overlapping) pass.  Variable 3 is simply
 * recomputed identically, which is harmless.
 */

    .section .rodata
    .p2align 5
CONE:   .double 1.0, 1.0, 1.0, 1.0
CT:     .double 2.0, 2.0, 2.0, 2.0
CTH:    .double 3.0, 3.0, 3.0, 3.0
CF:     .double 4.0, 4.0, 4.0, 4.0
CFI:    .double 5.0, 5.0, 5.0, 5.0
CSV:    .double 7.0, 7.0, 7.0, 7.0
CEL:    .double 11.0, 11.0, 11.0, 11.0
CQ:     .double 0.25, 0.25, 0.25, 0.25
C1312:  .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
CSIXTH: .double 0.16666666666666666, 0.16666666666666666, 0.16666666666666666, 0.16666666666666666
CEPS:   .double 1e-36, 1e-36, 1e-36, 1e-36
CD01:   .double 0.1, 0.1, 0.1, 0.1
CD06:   .double 0.6, 0.6, 0.6, 0.6
CD03:   .double 0.3, 0.3, 0.3, 0.3
CABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

    .text

/* ---------------------------------------------------------------------- */
/* One 4-wide pass; \off is the byte offset of the first variable (0 or 24) */
/*   r9  = q + 56*i   (so s0 is at \off+0, s1 at +56, ... s4 at +224)      */
/*   r10 = qm + 56*i, r11 = qp + 56*i                                      */
/*   ymm11 = broadcast flat[i]                                             */
/* ---------------------------------------------------------------------- */
    .macro WBODY off
    vmovupd \off+0(%r9),   %ymm0            /* s0 */
    vmovupd \off+56(%r9),  %ymm1            /* s1 */
    vmovupd \off+112(%r9), %ymm2            /* s2 */
    vmovupd \off+168(%r9), %ymm3            /* s3 */
    vmovupd \off+224(%r9), %ymm4            /* s4 */

    /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
    vaddpd  %ymm0, %ymm2, %ymm8
    vmulpd  CT(%rip), %ymm1, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8             /* t1 */
    vmulpd  CTH(%rip), %ymm2, %ymm9
    vaddpd  %ymm0, %ymm9, %ymm9
    vmulpd  CF(%rip), %ymm1, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9            /* t2 */
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  CQ(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm5             /* b1 */

    /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
    vaddpd  %ymm1, %ymm3, %ymm8
    vmulpd  CT(%rip), %ymm2, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8             /* t3 */
    vsubpd  %ymm3, %ymm1, %ymm9             /* t4 */
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  CQ(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm6             /* b2 */

    /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
    vaddpd  %ymm2, %ymm4, %ymm8
    vmulpd  CT(%rip), %ymm3, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8             /* t5 */
    vmulpd  CTH(%rip), %ymm2, %ymm9
    vaddpd  %ymm4, %ymm9, %ymm9
    vmulpd  CF(%rip), %ymm3, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9            /* t6 */
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  CQ(%rip), %ymm9, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm7             /* b3 */

    /* ---- tau = |b1 - b3| ---- */
    vsubpd  %ymm7, %ymm5, %ymm8
    vandpd  CABS(%rip), %ymm8, %ymm8        /* tau */

    /* ---- ck = 1 + tau/(bk + 1e-36) ---- */
    vaddpd  CEPS(%rip), %ymm5, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  CONE(%rip), %ymm9, %ymm5        /* c1 */
    vaddpd  CEPS(%rip), %ymm6, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  CONE(%rip), %ymm9, %ymm6        /* c2 */
    vaddpd  CEPS(%rip), %ymm7, %ymm9
    vdivpd  %ymm9, %ymm8, %ymm9
    vaddpd  CONE(%rip), %ymm9, %ymm7        /* c3 */

    /* ================= right face ================= */
    vmulpd  CD01(%rip), %ymm5, %ymm8        /* a1 = 0.1*c1 */
    vmulpd  CD06(%rip), %ymm6, %ymm9        /* a2 = 0.6*c2 */
    vmulpd  CD03(%rip), %ymm7, %ymm10       /* a3 = 0.3*c3 */
    vaddpd  %ymm9, %ymm8, %ymm12
    vaddpd  %ymm10, %ymm12, %ymm12          /* sum */
    vdivpd  %ymm12, %ymm8, %ymm8            /* w1 */
    vdivpd  %ymm12, %ymm9, %ymm9            /* w2 */
    vdivpd  %ymm12, %ymm10, %ymm10          /* w3 */

    /* p1 = (2*s0 - 7*s1 + 11*s2)/6 */
    vmulpd  CT(%rip), %ymm0, %ymm12
    vmulpd  CSV(%rip), %ymm1, %ymm13
    vsubpd  %ymm13, %ymm12, %ymm12
    vmulpd  CEL(%rip), %ymm2, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm8, %ymm12, %ymm14           /* r  = w1*p1 */

    /* p2 = (-s1 + 5*s2 + 2*s3)/6 */
    vmulpd  CFI(%rip), %ymm2, %ymm12
    vsubpd  %ymm1, %ymm12, %ymm12
    vmulpd  CT(%rip), %ymm3, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm9, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm14, %ymm14

    /* p3 = (2*s2 + 5*s3 - s4)/6 */
    vmulpd  CT(%rip), %ymm2, %ymm12
    vmulpd  CFI(%rip), %ymm3, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vsubpd  %ymm4, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm14, %ymm14          /* r */

    /* ================= left face ================= */
    vmulpd  CD03(%rip), %ymm5, %ymm8        /* a1 = 0.3*c1 */
    vmulpd  CD06(%rip), %ymm6, %ymm9        /* a2 = 0.6*c2 */
    vmulpd  CD01(%rip), %ymm7, %ymm10       /* a3 = 0.1*c3 */
    vaddpd  %ymm9, %ymm8, %ymm12
    vaddpd  %ymm10, %ymm12, %ymm12
    vdivpd  %ymm12, %ymm8, %ymm8            /* w1 */
    vdivpd  %ymm12, %ymm9, %ymm9            /* w2 */
    vdivpd  %ymm12, %ymm10, %ymm10          /* w3 */

    /* p1 = (-s0 + 5*s1 + 2*s2)/6 */
    vmulpd  CFI(%rip), %ymm1, %ymm12
    vsubpd  %ymm0, %ymm12, %ymm12
    vmulpd  CT(%rip), %ymm2, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm8, %ymm12, %ymm15           /* l = w1*p1 */

    /* p2 = (2*s1 + 5*s2 - s3)/6 */
    vmulpd  CT(%rip), %ymm1, %ymm12
    vmulpd  CFI(%rip), %ymm2, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vsubpd  %ymm3, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm9, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm15, %ymm15

    /* p3 = (11*s2 - 7*s3 + 2*s4)/6 */
    vmulpd  CEL(%rip), %ymm2, %ymm12
    vmulpd  CSV(%rip), %ymm3, %ymm13
    vsubpd  %ymm13, %ymm12, %ymm12
    vmulpd  CT(%rip), %ymm4, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12
    vmulpd  CSIXTH(%rip), %ymm12, %ymm12
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm15, %ymm15          /* l */

    /* ---- flattening: x = f*x + (1-f)*s2 ---- */
    vmovapd CONE(%rip), %ymm10
    vsubpd  %ymm11, %ymm10, %ymm10          /* 1-f */
    vmulpd  %ymm10, %ymm2, %ymm13           /* (1-f)*s2 */
    vmulpd  %ymm11, %ymm14, %ymm14
    vaddpd  %ymm13, %ymm14, %ymm14          /* r */
    vmulpd  %ymm11, %ymm15, %ymm15
    vaddpd  %ymm13, %ymm15, %ymm15          /* l */

    /* ---- monotonicity check: (r-s2)*(s2-l) <= 0  ->  r=l=s2 ---- */
    vsubpd  %ymm2, %ymm14, %ymm8
    vsubpd  %ymm15, %ymm2, %ymm9
    vmulpd  %ymm9, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vcmppd  $2, %ymm9, %ymm8, %ymm8         /* prod <= 0 */
    vblendvpd %ymm8, %ymm2, %ymm14, %ymm14
    vblendvpd %ymm8, %ymm2, %ymm15, %ymm15

    vmovupd %ymm14, \off+0(%r11)            /* qp */
    vmovupd %ymm15, \off+0(%r10)            /* qm */
    .endm

/* ---------------------------------------------------------------------- */
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    /* stash the floors in the red zone */
    vmovsd  %xmm0, -8(%rsp)                 /* smalldens */
    vmovsd  %xmm1, -16(%rsp)                /* smallpres */

    movq    %rsi, %r9                       /* q  */
    movq    %rcx, %r10                      /* qm */
    movq    %r8,  %r11                      /* qp */
    xorl    %eax, %eax

    .p2align 4
.Lloop:
    vbroadcastsd (%rdx), %ymm11             /* flat[i] */

    WBODY 0
    WBODY 24

    /* floors: density (v=0) and pressure (v=4) */
    vmovsd  0(%r10), %xmm0
    vmaxsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r10)
    vmovsd  0(%r11), %xmm0
    vmaxsd  -8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r11)
    vmovsd  32(%r10), %xmm0
    vmaxsd  -16(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r10)
    vmovsd  32(%r11), %xmm0
    vmaxsd  -16(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r11)

    addq    $56, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $8,  %rdx
    addq    $1,  %rax
    cmpq    %rdi, %rax
    jb      .Lloop

    vzeroupper
.Lret:
    ret
    .size spark_weno, .-spark_weno
    .section .note.GNU-stack,"",@progbits
