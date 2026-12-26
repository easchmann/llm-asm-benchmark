/* ni_faceflux: WENO reconstruction + HLL/HLLC face fluxes, x86-64 SysV, AVX2 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---- stack frame layout (relative to %rsp, 32-byte aligned) ---- */
        .equ    OFF_PREVP, 0            /* 7 doubles */
        .equ    OFF_QM,    64           /* 7 doubles */
        .equ    OFF_QP,    128          /* 7 doubles */
        .equ    OFF_UL,    192          /* 5 doubles */
        .equ    OFF_UR,    232
        .equ    OFF_FL,    272
        .equ    OFF_FR,    312
        .equ    OFF_US,    352
        .equ    OFF_UA,    392
        .equ    OFF_UB,    432
        .equ    OFF_TINY,  472
        .equ    OFF_SD,    480
        .equ    OFF_SP,    488
        .equ    OFF_CV,    496
        .equ    OFF_HYB,   504
        .equ    OFF_FVEC,  512          /* 4x f      (32-byte aligned) */
        .equ    OFF_OMF,   544          /* 4x (1-f)  (32-byte aligned) */
        .equ    FRAMESZ,   640

/* ============================================================= */
/* cons(): source = soff(%rsp), dest = doff(%rsp)                */
/* clobbers xmm0-xmm6                                            */
/* ============================================================= */
.macro CONS_S soff, doff
        vmovsd  \soff+0(%rsp), %xmm0            /* d   */
        vmovsd  %xmm0, \doff+0(%rsp)
        vmovsd  \soff+8(%rsp), %xmm1            /* vx  */
        vmovsd  \soff+16(%rsp), %xmm2           /* vy  */
        vmovsd  \soff+24(%rsp), %xmm3           /* vz  */
        vmulsd  %xmm0, %xmm1, %xmm4
        vmovsd  %xmm4, \doff+8(%rsp)
        vmulsd  %xmm0, %xmm2, %xmm4
        vmovsd  %xmm4, \doff+16(%rsp)
        vmulsd  %xmm0, %xmm3, %xmm4
        vmovsd  %xmm4, \doff+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5             /* v^2 */
        vmulsd  CHALF(%rip), %xmm0, %xmm6       /* 0.5*d */
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  \soff+48(%rsp), %xmm6, %xmm6
        vmovsd  %xmm6, \doff+32(%rsp)
.endm

/* same, but source is a primitive cell at soff(%r8) */
.macro CONS_R soff, doff
        vmovsd  \soff+0(%r8), %xmm0
        vmovsd  %xmm0, \doff+0(%rsp)
        vmovsd  \soff+8(%r8), %xmm1
        vmovsd  \soff+16(%r8), %xmm2
        vmovsd  \soff+24(%r8), %xmm3
        vmulsd  %xmm0, %xmm1, %xmm4
        vmovsd  %xmm4, \doff+8(%rsp)
        vmulsd  %xmm0, %xmm2, %xmm4
        vmovsd  %xmm4, \doff+16(%rsp)
        vmulsd  %xmm0, %xmm3, %xmm4
        vmovsd  %xmm4, \doff+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  CHALF(%rip), %xmm0, %xmm6
        vmulsd  %xmm5, %xmm6, %xmm6
        vaddsd  \soff+48(%r8), %xmm6, %xmm6
        vmovsd  %xmm6, \doff+32(%rsp)
.endm

/* ============================================================= */
/* phys(): q at qoff, u at uoff, result at foff (all %rsp)       */
/* clobbers xmm0-xmm1                                            */
/* ============================================================= */
.macro PHYS qoff, uoff, foff
        vmovsd  \qoff+8(%rsp), %xmm0            /* un */
        vmovsd  \uoff+0(%rsp), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, \foff+0(%rsp)
        vmovsd  \uoff+8(%rsp), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  \qoff+32(%rsp), %xmm1, %xmm1
        vmovsd  %xmm1, \foff+8(%rsp)
        vmovsd  \uoff+16(%rsp), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, \foff+16(%rsp)
        vmovsd  \uoff+24(%rsp), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, \foff+24(%rsp)
        vmovsd  \uoff+32(%rsp), %xmm1
        vaddsd  \qoff+32(%rsp), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, \foff+32(%rsp)
.endm

/* ============================================================= */
/* star(): q at qoff, u at uoff, bound in xmm6, contact in xmm7, */
/*         pstar in xmm8; result -> OFF_US                       */
/* clobbers xmm1-xmm5                                            */
/* ============================================================= */
.macro STAR qoff, uoff
        vmovsd  \qoff+8(%rsp), %xmm1            /* un    */
        vsubsd  %xmm1, %xmm6, %xmm2             /* numer */
        vsubsd  %xmm7, %xmm6, %xmm3             /* denom */
        vmovsd  \qoff+0(%rsp), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4             /* us0 */
        vmovsd  %xmm4, OFF_US+0(%rsp)
        vmulsd  %xmm7, %xmm4, %xmm5             /* us1 */
        vmovsd  %xmm5, OFF_US+8(%rsp)
        vmovsd  \uoff+16(%rsp), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, OFF_US+16(%rsp)
        vmovsd  \uoff+24(%rsp), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, OFF_US+24(%rsp)
        vmovsd  \uoff+32(%rsp), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4             /* u4*numer */
        vmulsd  %xmm7, %xmm8, %xmm5             /* pstar*contact */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  \qoff+32(%rsp), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5             /* p*un */
        vsubsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, OFF_US+32(%rsp)
.endm

/* ============================================================= */
/* WENO reconstruction for 4 components starting at byte \off    */
/* cell base pointer in %r8, f/(1-f) in OFF_FVEC/OFF_OMF         */
/* ============================================================= */
.macro RECON off
        vmovupd -112+\off(%r8), %ymm0           /* s0 */
        vmovupd -56+\off(%r8), %ymm1            /* s1 */
        vmovupd \off(%r8), %ymm2                /* s2 */
        vmovupd 56+\off(%r8), %ymm3             /* s3 */
        vmovupd 112+\off(%r8), %ymm4            /* s4 */

        /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
        vmulpd  C2(%rip), %ymm0, %ymm11
        vmulpd  C7(%rip), %ymm1, %ymm12
        vsubpd  %ymm12, %ymm11, %ymm11
        vmulpd  C11(%rip), %ymm2, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm5
        /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
        vmulpd  C5(%rip), %ymm2, %ymm11
        vsubpd  %ymm1, %ymm11, %ymm11
        vmulpd  C2(%rip), %ymm3, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm6
        /* cp3 = (2*s2 + 5*s3 - s4)/6 */
        vmulpd  C2(%rip), %ymm2, %ymm11
        vmulpd  C5(%rip), %ymm3, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vsubpd  %ymm4, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm7
        /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
        vmulpd  C5(%rip), %ymm1, %ymm11
        vsubpd  %ymm0, %ymm11, %ymm11
        vmulpd  C2(%rip), %ymm2, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm8
        /* cm2 = (2*s1 + 5*s2 - s3)/6 */
        vmulpd  C2(%rip), %ymm1, %ymm11
        vmulpd  C5(%rip), %ymm2, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vsubpd  %ymm3, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm9
        /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
        vmulpd  C11(%rip), %ymm2, %ymm11
        vmulpd  C7(%rip), %ymm3, %ymm12
        vsubpd  %ymm12, %ymm11, %ymm11
        vmulpd  C2(%rip), %ymm4, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm10

        /* b1 */
        vmulpd  C2(%rip), %ymm1, %ymm11
        vsubpd  %ymm11, %ymm0, %ymm11
        vaddpd  %ymm2, %ymm11, %ymm11           /* t = s0-2s1+s2 */
        vmulpd  C4(%rip), %ymm1, %ymm12
        vsubpd  %ymm12, %ymm0, %ymm12
        vmulpd  C3(%rip), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12          /* u = s0-4s1+3s2 */
        vmulpd  %ymm11, %ymm11, %ymm11
        vmulpd  %ymm12, %ymm12, %ymm12
        vmulpd  C1312(%rip), %ymm11, %ymm11
        vmulpd  C025(%rip), %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm13
        /* b2 */
        vmulpd  C2(%rip), %ymm2, %ymm11
        vsubpd  %ymm11, %ymm1, %ymm11
        vaddpd  %ymm3, %ymm11, %ymm11           /* t = s1-2s2+s3 */
        vsubpd  %ymm3, %ymm1, %ymm12            /* u = s1-s3 */
        vmulpd  %ymm11, %ymm11, %ymm11
        vmulpd  %ymm12, %ymm12, %ymm12
        vmulpd  C1312(%rip), %ymm11, %ymm11
        vmulpd  C025(%rip), %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm14
        /* b3 */
        vmulpd  C2(%rip), %ymm3, %ymm11
        vsubpd  %ymm11, %ymm2, %ymm11
        vaddpd  %ymm4, %ymm11, %ymm11           /* t = s2-2s3+s4 */
        vmulpd  C3(%rip), %ymm2, %ymm12
        vmulpd  C4(%rip), %ymm3, %ymm15
        vsubpd  %ymm15, %ymm12, %ymm12
        vaddpd  %ymm4, %ymm12, %ymm12           /* u = 3s2-4s3+s4 */
        vmulpd  %ymm11, %ymm11, %ymm11
        vmulpd  %ymm12, %ymm12, %ymm12
        vmulpd  C1312(%rip), %ymm11, %ymm11
        vmulpd  C025(%rip), %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm15

        /* tau = |b1-b3| ; b = 1 + tau/(b+1e-36) */
        vsubpd  %ymm15, %ymm13, %ymm11
        vandpd  ABSM(%rip), %ymm11, %ymm11
        vaddpd  C1EM36(%rip), %ymm13, %ymm13
        vdivpd  %ymm13, %ymm11, %ymm13
        vaddpd  C1V(%rip), %ymm13, %ymm13
        vaddpd  C1EM36(%rip), %ymm14, %ymm14
        vdivpd  %ymm14, %ymm11, %ymm14
        vaddpd  C1V(%rip), %ymm14, %ymm14
        vaddpd  C1EM36(%rip), %ymm15, %ymm15
        vdivpd  %ymm15, %ymm11, %ymm15
        vaddpd  C1V(%rip), %ymm15, %ymm15

        /* up */
        vmulpd  C01(%rip), %ymm13, %ymm0
        vmulpd  C06(%rip), %ymm14, %ymm1
        vmulpd  C03(%rip), %ymm15, %ymm3
        vaddpd  %ymm1, %ymm0, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4             /* sum */
        vdivpd  %ymm4, %ymm0, %ymm11
        vmulpd  %ymm5, %ymm11, %ymm11
        vdivpd  %ymm4, %ymm1, %ymm12
        vmulpd  %ymm6, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  %ymm4, %ymm3, %ymm12
        vmulpd  %ymm7, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11          /* up */

        /* um */
        vmulpd  C03(%rip), %ymm13, %ymm0
        vmulpd  C06(%rip), %ymm14, %ymm1
        vmulpd  C01(%rip), %ymm15, %ymm3
        vaddpd  %ymm1, %ymm0, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vdivpd  %ymm4, %ymm0, %ymm12
        vmulpd  %ymm8, %ymm12, %ymm12
        vdivpd  %ymm4, %ymm1, %ymm13
        vmulpd  %ymm9, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  %ymm4, %ymm3, %ymm13
        vmulpd  %ymm10, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12          /* um */

        /* flattening */
        vmulpd  OFF_FVEC(%rsp), %ymm12, %ymm12
        vmulpd  OFF_OMF(%rsp), %ymm2, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vmulpd  OFF_FVEC(%rsp), %ymm11, %ymm11
        vaddpd  %ymm13, %ymm11, %ymm11

        /* monotonicity check */
        vsubpd  %ymm2, %ymm11, %ymm13
        vsubpd  %ymm12, %ymm2, %ymm14
        vmulpd  %ymm14, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vcmppd  $2, %ymm14, %ymm13, %ymm13
        vblendvpd %ymm13, %ymm2, %ymm12, %ymm12
        vblendvpd %ymm13, %ymm2, %ymm11, %ymm11
        vmovupd %ymm12, OFF_QM+\off(%rsp)
        vmovupd %ymm11, OFF_QP+\off(%rsp)
.endm

/* ============================================================= */
ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAMESZ, %rsp
        andq    $-32, %rsp

        movq    %rdi, %r15                      /* n      */
        movq    %rsi, %r12                      /* q      */
        movq    %rdx, %r13                      /* shock  */
        movq    %rcx, OFF_HYB(%rsp)             /* hybrid */
        movq    %r8, %r14                       /* flux   */
        vmovsd  %xmm0, OFF_TINY(%rsp)
        vmovsd  %xmm1, OFF_SD(%rsp)
        vmovsd  %xmm2, OFF_SP(%rsp)
        vmovsd  %xmm3, OFF_CV(%rsp)

        movq    $-1, %rbx                       /* c = -1 */
        leaq    112(%r12), %r8                  /* &Q(c,0) */

.Lloop:
/* ------------------- flattening(q, c) ------------------- */
        vmovsd  88(%r8), %xmm4                  /* P(c+1) */
        vsubsd  -24(%r8), %xmm4, %xmm4          /* dp     */
        vmovsd  144(%r8), %xmm5                 /* P(c+2) */
        vsubsd  -80(%r8), %xmm5, %xmm5          /* dp2    */
        vandpd  ABSM(%rip), %xmm4, %xmm4
        vandpd  ABSM(%rip), %xmm5, %xmm5
        vmaxsd  C1EM99(%rip), %xmm5, %xmm5
        vdivsd  %xmm5, %xmm4, %xmm6             /* b */
        vmovsd  40(%r8), %xmm7
        vmulsd  32(%r8), %xmm7, %xmm7
        vdivsd  %xmm7, %xmm4, %xmm7             /* z */
        vmovsd  C085(%rip), %xmm8
        vsubsd  %xmm6, %xmm8, %xmm8
        vdivsd  C01(%rip), %xmm8, %xmm8
        vminsd  C1V(%rip), %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        vmaxsd  %xmm9, %xmm8, %xmm8             /* a */
        vmovsd  C1V(%rip), %xmm10               /* f = 1.0 */
        vmovsd  64(%r8), %xmm11                 /* vx(c+1) */
        vcomisd 8(%r8), %xmm11
        jae     .Lnoflat
        vmovsd  C075(%rip), %xmm12
        vsubsd  %xmm7, %xmm12, %xmm12
        vdivsd  CHALF(%rip), %xmm12, %xmm12
        vminsd  C1V(%rip), %xmm12, %xmm12
        vmaxsd  %xmm12, %xmm8, %xmm10
.Lnoflat:
        vminsd  C1V(%rip), %xmm10, %xmm10
        vbroadcastsd %xmm10, %ymm0
        vmovapd %ymm0, OFF_FVEC(%rsp)
        vmovsd  C1V(%rip), %xmm1
        vsubsd  %xmm10, %xmm1, %xmm1
        vbroadcastsd %xmm1, %ymm1
        vmovapd %ymm1, OFF_OMF(%rsp)

/* ------------------- reconstruct ------------------- */
        RECON   0
        RECON   24

        vmovsd  OFF_QM+0(%rsp), %xmm0
        vmaxsd  OFF_SD(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_QM+0(%rsp)
        vmovsd  OFF_QM+32(%rsp), %xmm0
        vmaxsd  OFF_SP(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_QM+32(%rsp)
        vmovsd  OFF_QP+0(%rsp), %xmm0
        vmaxsd  OFF_SD(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_QP+0(%rsp)
        vmovsd  OFF_QP+32(%rsp), %xmm0
        vmaxsd  OFF_SP(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_QP+32(%rsp)

        cmpq    $0, %rbx
        jl      .Lnext

/* ------------------- face flux ------------------- */
        imulq   $40, %rbx, %rax
        leaq    (%r14,%rax), %rdi               /* F = flux + 5*c */

        xorl    %r11d, %r11d                    /* hll flag */
        cmpq    $0, OFF_HYB(%rsp)
        je      .Lhflag
        movq    (%r13,%rbx,8), %rax
        orq     8(%r13,%rbx,8), %rax
        je      .Lhflag
        movl    $1, %r11d
.Lhflag:
        /* m = min(Ld,Rd,Lp,Rp) */
        vmovsd  OFF_PREVP+0(%rsp), %xmm0
        vminsd  OFF_QM+0(%rsp), %xmm0, %xmm0
        vminsd  OFF_PREVP+32(%rsp), %xmm0, %xmm0
        vminsd  OFF_QM+32(%rsp), %xmm0, %xmm0
        vcomisd OFF_TINY(%rsp), %xmm0
        jae     .Lnot_small
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)
        vmovsd  %xmm0, 8(%rdi)
        vmovsd  %xmm0, 16(%rdi)
        vmovsd  %xmm0, 24(%rdi)
        vmovsd  %xmm0, 32(%rdi)
        jmp     .Lriem_done

.Lnot_small:
        vmovsd  OFF_PREVP+40(%rsp), %xmm1
        vmulsd  OFF_PREVP+32(%rsp), %xmm1, %xmm1
        vdivsd  OFF_PREVP+0(%rsp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1             /* al */
        vmovsd  OFF_QM+40(%rsp), %xmm2
        vmulsd  OFF_QM+32(%rsp), %xmm2, %xmm2
        vdivsd  OFF_QM+0(%rsp), %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2             /* ar */
        vmovsd  OFF_PREVP+8(%rsp), %xmm3        /* Lvx */
        vmovsd  OFF_QM+8(%rsp), %xmm4           /* Rvx */
        vsubsd  %xmm1, %xmm3, %xmm14
        vsubsd  %xmm2, %xmm4, %xmm5
        vminsd  %xmm5, %xmm14, %xmm14           /* sl */
        vaddsd  %xmm1, %xmm3, %xmm15
        vaddsd  %xmm2, %xmm4, %xmm5
        vmaxsd  %xmm5, %xmm15, %xmm15           /* sr */

        CONS_S  OFF_PREVP, OFF_UL
        CONS_S  OFF_QM, OFF_UR
        PHYS    OFF_PREVP, OFF_UL, OFF_FL
        PHYS    OFF_QM, OFF_UR, OFF_FR

        vxorpd  %xmm0, %xmm0, %xmm0
        testq   %r11, %r11
        jz      .Lnot_hll

        vcomisd %xmm0, %xmm14
        ja      .Lcopy_fl
        vcomisd %xmm0, %xmm15
        jb      .Lcopy_fr
        /* HLL average */
        vmulsd  %xmm14, %xmm15, %xmm3           /* sr*sl */
        vsubsd  %xmm14, %xmm15, %xmm4           /* sr-sl */
        xorq    %rcx, %rcx
.Lhllv:
        vmovsd  OFF_FL(%rsp,%rcx,8), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  OFF_FR(%rsp,%rcx,8), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  OFF_UR(%rsp,%rcx,8), %xmm2
        vsubsd  OFF_UL(%rsp,%rcx,8), %xmm2, %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vdivsd  %xmm4, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lhllv
        jmp     .Lriem_done

.Lnot_hll:
        vcomisd %xmm0, %xmm14
        jae     .Lcopy_fl
        vcomisd %xmm0, %xmm15
        jb      .Lcopy_fr
        /* HLLC */
        vmovsd  OFF_PREVP+8(%rsp), %xmm1        /* Lvx */
        vsubsd  %xmm1, %xmm14, %xmm5
        vmulsd  OFF_PREVP+0(%rsp), %xmm5, %xmm5 /* lm */
        vmovsd  OFF_QM+8(%rsp), %xmm2           /* Rvx */
        vsubsd  %xmm2, %xmm15, %xmm6
        vmulsd  OFF_QM+0(%rsp), %xmm6, %xmm6    /* rm */
        vmulsd  %xmm2, %xmm6, %xmm7             /* rm*Rvx */
        vmulsd  %xmm1, %xmm5, %xmm9             /* lm*Lvx */
        vsubsd  %xmm9, %xmm7, %xmm7
        vaddsd  OFF_PREVP+32(%rsp), %xmm7, %xmm7
        vsubsd  OFF_QM+32(%rsp), %xmm7, %xmm7
        vsubsd  %xmm5, %xmm6, %xmm9             /* rm-lm */
        vdivsd  %xmm9, %xmm7, %xmm7             /* contact */
        vsubsd  %xmm1, %xmm7, %xmm8
        vmulsd  %xmm5, %xmm8, %xmm8
        vaddsd  OFF_PREVP+32(%rsp), %xmm8, %xmm8 /* pstar */
        vxorpd  %xmm0, %xmm0, %xmm0
        vcomisd %xmm0, %xmm7
        jb      .Lcneg

        vmovapd %xmm14, %xmm6
        STAR    OFF_PREVP, OFF_UL
        xorq    %rcx, %rcx
.LsL:
        vmovsd  OFF_US(%rsp,%rcx,8), %xmm1
        vsubsd  OFF_UL(%rsp,%rcx,8), %xmm1, %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vaddsd  OFF_FL(%rsp,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .LsL
        jmp     .Lriem_done

.Lcneg:
        vmovapd %xmm15, %xmm6
        STAR    OFF_QM, OFF_UR
        xorq    %rcx, %rcx
.LsR:
        vmovsd  OFF_US(%rsp,%rcx,8), %xmm1
        vsubsd  OFF_UR(%rsp,%rcx,8), %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  OFF_FR(%rsp,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .LsR
        jmp     .Lriem_done

.Lcopy_fl:
        xorq    %rcx, %rcx
.Lcfl:
        vmovsd  OFF_FL(%rsp,%rcx,8), %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lcfl
        jmp     .Lriem_done

.Lcopy_fr:
        xorq    %rcx, %rcx
.Lcfr:
        vmovsd  OFF_FR(%rsp,%rcx,8), %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lcfr

/* ------------------- artificial viscosity ------------------- */
.Lriem_done:
        vmovsd  OFF_CV(%rsp), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Lnext
        vmovsd  -48(%r8), %xmm2                 /* a[VELX] */
        vsubsd  8(%r8), %xmm2, %xmm2            /* d */
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm0, %xmm13            /* nu */
        CONS_R  -56, OFF_UA
        CONS_R  0, OFF_UB
        xorq    %rcx, %rcx
.Lvis:
        vmovsd  OFF_UA(%rsp,%rcx,8), %xmm1
        vsubsd  OFF_UB(%rsp,%rcx,8), %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1
        vaddsd  (%rdi,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rcx,8)
        incq    %rcx
        cmpq    $5, %rcx
        jb      .Lvis

/* ------------------- prevp = qp ; next cell ------------------- */
.Lnext:
        vmovupd OFF_QP(%rsp), %ymm0
        vmovupd %ymm0, OFF_PREVP(%rsp)
        vmovupd OFF_QP+24(%rsp), %ymm0
        vmovupd %ymm0, OFF_PREVP+24(%rsp)

        addq    $56, %r8
        incq    %rbx
        cmpq    %r15, %rbx
        jle     .Lloop

        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ============================================================= */
        .section .rodata
        .align  32
C2:     .double 2.0, 2.0, 2.0, 2.0
C3:     .double 3.0, 3.0, 3.0, 3.0
C4:     .double 4.0, 4.0, 4.0, 4.0
C5:     .double 5.0, 5.0, 5.0, 5.0
C6:     .double 6.0, 6.0, 6.0, 6.0
C7:     .double 7.0, 7.0, 7.0, 7.0
C11:    .double 11.0, 11.0, 11.0, 11.0
C1312:  .quad   0x3FF1555555555555, 0x3FF1555555555555
        .quad   0x3FF1555555555555, 0x3FF1555555555555
C025:   .double 0.25, 0.25, 0.25, 0.25
C1EM36: .double 1e-36, 1e-36, 1e-36, 1e-36
C1V:    .double 1.0, 1.0, 1.0, 1.0
C01:    .quad   0x3FB999999999999A, 0x3FB999999999999A
        .quad   0x3FB999999999999A, 0x3FB999999999999A
C06:    .quad   0x3FE3333333333333, 0x3FE3333333333333
        .quad   0x3FE3333333333333, 0x3FE3333333333333
C03:    .quad   0x3FD3333333333333, 0x3FD3333333333333
        .quad   0x3FD3333333333333, 0x3FD3333333333333
ABSM:   .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
CHALF:  .double 0.5
C075:   .double 0.75
C085:   .quad   0x3FEB333333333333
C1EM99: .double 1e-99
        .section .note.GNU-stack,"",@progbits
