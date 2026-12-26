/*--------------------------------------------------------------------------
 * spark_weno: 5th-order WENO-Z finite-volume reconstruction (7 variables)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * System V AMD64: rdi = n, rsi = q, rdx = flat, xmm0 = smalldens,
 *                 xmm1 = smallpres, rcx = qm, r8 = qp
 *
 * Per cell the 7 variables (56 bytes) are processed as two overlapping
 * 4-wide AVX groups: vars 0..3 at offset 0 and vars 3..6 at offset 24.
 * Variable 3 is reconstructed twice with bit-identical results, so the
 * overlapping store is harmless, and all loads stay inside the q array
 * even for the last cell (loads of group 1 end exactly at the last byte
 * of cell n+1).
 *
 * Register map:  rax = i, rdi = n, rdx = flat,
 *                r9  = q + 56*(i+2)   ("cell i" base; q[0] is cell -2)
 *                r10 = qm + 56*i,  r11 = qp + 56*i
 *                ymm0-ymm15 are all used by the WGROUP macro.
 *------------------------------------------------------------------------*/

/* WENO-Z body for one 4-wide group.  \goff = 0 (vars 0-3) or 24 (vars 3-6).
 * Uses ymm0-ymm15.  Loads stencil cells i-2..i+2 relative to r9,
 * broadcasts flat[i] from (rdx,rax,8), stores 4 doubles of qm to
 * \goff(r10) and qp to \goff(r11).                                    */
.macro WGROUP goff
    vmovupd \goff-112(%r9), %ymm0     /* s0 = cell i-2 */
    vmovupd \goff-56(%r9),  %ymm1     /* s1 = cell i-1 */
    vmovupd \goff(%r9),     %ymm2     /* s2 = cell i   */
    vmovupd \goff+56(%r9),  %ymm3     /* s3 = cell i+1 */
    vmovupd \goff+112(%r9), %ymm4     /* s4 = cell i+2 */

    /* ---- b1 = 13/12*t1a^2 + 1/4*t1b^2, t1b = t1a + 2*(s2-s1) ---- */
    vmovapd %ymm1, %ymm5
    vaddpd  %ymm1, %ymm5, %ymm5       /* 2 s1 */
    vmovapd %ymm0, %ymm6
    vsubpd  %ymm5, %ymm6, %ymm6       /* s0 - 2 s1 */
    vaddpd  %ymm6, %ymm2, %ymm5       /* t1a = s0 - 2 s1 + s2 */
    vsubpd  %ymm1, %ymm2, %ymm6       /* s2 - s1 */
    vaddpd  %ymm6, %ymm6, %ymm6       /* 2 (s2 - s1) */
    vaddpd  %ymm6, %ymm5, %ymm6       /* t1b = s0 - 4 s1 + 3 s2 */
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  C1312(%rip), %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  C14(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5       /* b1 */

    /* ---- b2 = 13/12*t2a^2 + 1/4*t2b^2 ---- */
    vmovapd %ymm2, %ymm6
    vaddpd  %ymm2, %ymm6, %ymm6       /* 2 s2 */
    vmovapd %ymm1, %ymm7
    vsubpd  %ymm6, %ymm7, %ymm7       /* s1 - 2 s2 */
    vaddpd  %ymm3, %ymm7, %ymm7       /* t2a = s1 - 2 s2 + s3 */
    vsubpd  %ymm3, %ymm1, %ymm6       /* t2b = s1 - s3 */
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  C1312(%rip), %ymm7, %ymm7
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  C14(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm7, %ymm6       /* b2 */

    /* ---- b3 = 13/12*t3a^2 + 1/4*t3b^2, t3b = t3a + 2*(s2-s3) ---- */
    vmovapd %ymm3, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm7       /* 2 s3 */
    vmovapd %ymm2, %ymm8
    vsubpd  %ymm7, %ymm8, %ymm8       /* s2 - 2 s3 */
    vaddpd  %ymm4, %ymm8, %ymm8       /* t3a = s2 - 2 s3 + s4 */
    vsubpd  %ymm3, %ymm2, %ymm7       /* s2 - s3 */
    vaddpd  %ymm7, %ymm7, %ymm7       /* 2 (s2 - s3) */
    vaddpd  %ymm7, %ymm8, %ymm7       /* t3b = 3 s2 - 4 s3 + s4 */
    vmulpd  %ymm8, %ymm8, %ymm8
    vmulpd  C1312(%rip), %ymm8, %ymm8
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  C14(%rip), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm8, %ymm7       /* b3 */

    /* ---- tau = |b1 - b3| ---- */
    vsubpd  %ymm7, %ymm5, %ymm8
    vandpd  ABSM(%rip), %ymm8, %ymm8  /* tau */

    /* ---- c_k = 1 + tau / (b_k + 1e-36) ---- */
    vaddpd  CEPS(%rip), %ymm5, %ymm5
    vdivpd  %ymm5, %ymm8, %ymm5
    vaddpd  CONE(%rip), %ymm5, %ymm5  /* c1 */
    vaddpd  CEPS(%rip), %ymm6, %ymm6
    vdivpd  %ymm6, %ymm8, %ymm6
    vaddpd  CONE(%rip), %ymm6, %ymm6  /* c2 */
    vaddpd  CEPS(%rip), %ymm7, %ymm7
    vdivpd  %ymm7, %ymm8, %ymm7
    vaddpd  CONE(%rip), %ymm7, %ymm7  /* c3 */

    /* ---- unnormalised weights ---- */
    vmulpd  W01(%rip), %ymm5, %ymm9   /* a = 0.1 c1 */
    vmulpd  W06(%rip), %ymm6, %ymm10  /* b = 0.6 c2 */
    vmulpd  W03(%rip), %ymm7, %ymm11  /* c = 0.3 c3 */
    vmulpd  W03(%rip), %ymm5, %ymm12  /* d = 0.3 c1 */
    vmulpd  W01(%rip), %ymm7, %ymm13  /* e = 0.1 c3 */

    /* ---- right face = (a*R1 + b*R2 + c*R3) / ((a+b+c)*6) ---- */
    vmulpd  C2M(%rip),  %ymm0, %ymm14 /* 2 s0 */
    vmulpd  C7M(%rip),  %ymm1, %ymm15 /* 7 s1 */
    vsubpd  %ymm15, %ymm14, %ymm14
    vmulpd  C11M(%rip), %ymm2, %ymm15 /* 11 s2 */
    vaddpd  %ymm15, %ymm14, %ymm14    /* R1raw = 2s0 - 7s1 + 11s2 */
    vmulpd  %ymm9,  %ymm14, %ymm14
    vmulpd  C5M(%rip),  %ymm2, %ymm15 /* 5 s2 */
    vsubpd  %ymm1,  %ymm15, %ymm15
    vmulpd  C2M(%rip),  %ymm3, %ymm5  /* 2 s3 */
    vaddpd  %ymm5,  %ymm15, %ymm15    /* R2raw = -s1 + 5s2 + 2s3 */
    vmulpd  %ymm10, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vmulpd  C2M(%rip),  %ymm2, %ymm15 /* 2 s2 */
    vmulpd  C5M(%rip),  %ymm3, %ymm5  /* 5 s3 */
    vaddpd  %ymm5,  %ymm15, %ymm15
    vsubpd  %ymm4,  %ymm15, %ymm15    /* R3raw = 2s2 + 5s3 - s4 */
    vmulpd  %ymm11, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14    /* numR */
    vaddpd  %ymm10, %ymm9,  %ymm15
    vaddpd  %ymm11, %ymm15, %ymm15    /* wsumR */
    vdivpd  %ymm15, %ymm14, %ymm14
    vdivpd  C6V(%rip), %ymm14, %ymm14 /* right (unmixed) */

    /* ---- left face = (d*L1 + b*L2 + e*L3) / ((d+b+e)*6) ---- */
    vmulpd  C5M(%rip),  %ymm1, %ymm15 /* 5 s1 */
    vsubpd  %ymm0,  %ymm15, %ymm15
    vmulpd  C2M(%rip),  %ymm2, %ymm5  /* 2 s2 */
    vaddpd  %ymm5,  %ymm15, %ymm15    /* L1raw = -s0 + 5s1 + 2s2 */
    vmulpd  %ymm12, %ymm15, %ymm11
    vmulpd  C2M(%rip),  %ymm1, %ymm15 /* 2 s1 */
    vmulpd  C5M(%rip),  %ymm2, %ymm5  /* 5 s2 */
    vaddpd  %ymm5,  %ymm15, %ymm15
    vsubpd  %ymm3,  %ymm15, %ymm15    /* L2raw = 2s1 + 5s2 - s3 */
    vmulpd  %ymm10, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm11, %ymm11
    vmulpd  C11M(%rip), %ymm2, %ymm15 /* 11 s2 */
    vmulpd  C7M(%rip),  %ymm3, %ymm5  /* 7 s3 */
    vsubpd  %ymm5,  %ymm15, %ymm15
    vmulpd  C2M(%rip),  %ymm4, %ymm5  /* 2 s4 */
    vaddpd  %ymm5,  %ymm15, %ymm15    /* L3raw = 11s2 - 7s3 + 2s4 */
    vmulpd  %ymm13, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm11, %ymm11    /* numL */
    vaddpd  %ymm10, %ymm12, %ymm15
    vaddpd  %ymm13, %ymm15, %ymm15    /* wsumL */
    vdivpd  %ymm15, %ymm11, %ymm11
    vdivpd  C6V(%rip), %ymm11, %ymm11 /* left (unmixed) */

    /* ---- mix: face = f*face + (1-f)*s2 ---- */
    vbroadcastsd (%rdx,%rax,8), %ymm9 /* f = flat[i] */
    vmovapd CONE(%rip), %ymm15
    vsubpd  %ymm9,  %ymm15, %ymm15    /* 1 - f */
    vmulpd  %ymm9,  %ymm14, %ymm14
    vmulpd  %ymm15, %ymm2,  %ymm13
    vaddpd  %ymm13, %ymm14, %ymm14    /* right mixed */
    vmulpd  %ymm9,  %ymm11, %ymm11
    vmulpd  %ymm15, %ymm2,  %ymm13
    vaddpd  %ymm13, %ymm11, %ymm11    /* left mixed */

    /* ---- if (right - s2)*(s2 - left) <= 0, both faces = s2 ---- */
    vsubpd  %ymm2,  %ymm14, %ymm9     /* right - s2 */
    vsubpd  %ymm11, %ymm2,  %ymm15    /* s2 - left */
    vmulpd  %ymm15, %ymm9,  %ymm9
    vxorpd  %ymm15, %ymm15, %ymm15
    vcmppd  $2, %ymm15, %ymm9, %ymm9  /* mask = (prod <= 0), LE_OS */
    vblendvpd %ymm9, %ymm2, %ymm14, %ymm14
    vblendvpd %ymm9, %ymm2, %ymm11, %ymm11

    vmovupd %ymm11, \goff(%r10)       /* qm (left face)  vars */
    vmovupd %ymm14, \goff(%r11)       /* qp (right face) vars */
.endm

    .globl  spark_weno
    .type   spark_weno, @function
spark_weno:
    subq    $24, %rsp
    vmovsd  %xmm0, (%rsp)             /* smalldens */
    vmovsd  %xmm1, 8(%rsp)            /* smallpres */

    leaq    112(%rsi), %r9            /* &q[14] = data of cell 0 */
    movq    %rcx, %r10                /* qm row pointer */
    movq    %r8,  %r11                /* qp row pointer */
    xorl    %eax, %eax                /* i = 0 */

.Lcell_loop:
    WGROUP  0                         /* vars 0..3 */
    WGROUP  24                        /* vars 3..6 */

    /* ---- density >= smalldens, pressure >= smallpres on both faces */
    vmovsd  (%r10), %xmm12
    vmovsd  (%r11), %xmm13
    vmovsd  (%rsp), %xmm14
    vmaxsd  %xmm14, %xmm12, %xmm12
    vmaxsd  %xmm14, %xmm13, %xmm13
    vmovsd  %xmm12, (%r10)
    vmovsd  %xmm13, (%r11)
    vmovsd  32(%r10), %xmm12
    vmovsd  32(%r11), %xmm13
    vmovsd  8(%rsp), %xmm14
    vmaxsd  %xmm14, %xmm12, %xmm12
    vmaxsd  %xmm14, %xmm13, %xmm13
    vmovsd  %xmm12, 32(%r10)
    vmovsd  %xmm13, 32(%r11)

    addq    $1,  %rax
    addq    $56, %r9
    addq    $56, %r10
    addq    $56, %r11
    cmpq    %rdi, %rax
    jb      .Lcell_loop

    addq    $24, %rsp
    vzeroupper
    ret
    .size   spark_weno, .-spark_weno

/*--------------------------------------------------------------------------
 * Vector constants (4 copies each, 32-byte aligned)
 *------------------------------------------------------------------------*/
    .section .rodata
    .p2align 5
C1312:  .double 1.0833333333333333333, 1.0833333333333333333
        .double 1.0833333333333333333, 1.0833333333333333333
C14:    .double 0.25, 0.25, 0.25, 0.25
CONE:   .double 1.0, 1.0, 1.0, 1.0
CEPS:   .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
W01:    .double 0.1, 0.1, 0.1, 0.1
W03:    .double 0.3, 0.3, 0.3, 0.3
W06:    .double 0.6, 0.6, 0.6, 0.6
C2M:    .double 2.0, 2.0, 2.0, 2.0
C5M:    .double 5.0, 5.0, 5.0, 5.0
C6V:    .double 6.0, 6.0, 6.0, 6.0
C7M:    .double 7.0, 7.0, 7.0, 7.0
C11M:   .double 11.0, 11.0, 11.0, 11.0
ABSM:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
