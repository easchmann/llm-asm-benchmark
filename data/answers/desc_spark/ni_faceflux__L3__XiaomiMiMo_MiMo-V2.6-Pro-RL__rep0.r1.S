/*
 * ni_faceflux -- x86-64 assembly implementation
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 */

        .text

/*
 * WENOV voff : WENO-5 reconstruction of the 7 variables of cell c (32-bit
 *              vector part starting at variable voff in the cell, 4 lanes),
 *              producing both the right- and the left-face value, mixed with
 *              the flattening coefficient and stored as
 *              R = [rsp+0x40+voff] and L = [rsp+0x00+voff].
 */
        .macro  WENOV voff
        vmovupd -112+\voff(%rbp), %ymm0        /* s0 */
        vmovupd -56+\voff(%rbp), %ymm1         /* s1 */
        vmovupd \voff(%rbp), %ymm2             /* s2 */
        vmovupd 56+\voff(%rbp), %ymm3          /* s3 */
        vmovupd 112+\voff(%rbp), %ymm4         /* s4 */

        /* b1 */
        vmulpd  k_2(%rip), %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  k_1312(%rip), %ymm5, %ymm5
        vmulpd  k_4(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm6
        vmulpd  k_3(%rip), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  k_quart(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5            /* b1 */

        /* b2 */
        vmulpd  k_2(%rip), %ymm2, %ymm6
        vsubpd  %ymm6, %ymm1, %ymm6
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  k_1312(%rip), %ymm6, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  k_quart(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6            /* b2 */

        /* b3 */
        vmulpd  k_2(%rip), %ymm3, %ymm7
        vsubpd  %ymm7, %ymm2, %ymm7
        vaddpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  k_1312(%rip), %ymm7, %ymm7
        vmulpd  k_3(%rip), %ymm2, %ymm8
        vmulpd  k_4(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  k_quart(%rip), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7            /* b3 */

        /* tau = |b1 - b3| , c_k = 1 + tau/(b_k+1e-36) */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  k_abs(%rip), %ymm8, %ymm8      /* tau */

        vaddpd  k_eps36(%rip), %ymm5, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm5
        vaddpd  k_one(%rip), %ymm5, %ymm5      /* c1 */
        vaddpd  k_eps36(%rip), %ymm6, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm6
        vaddpd  k_one(%rip), %ymm6, %ymm6      /* c2 */
        vaddpd  k_eps36(%rip), %ymm7, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm7
        vaddpd  k_one(%rip), %ymm7, %ymm7      /* c3 */

        /* denR = .1c1+.6c2+.3c3 , denL = .3c1+.6c2+.1c3 */
        vmulpd  k_w1(%rip), %ymm5, %ymm8
        vmulpd  k_w2(%rip), %ymm6, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm8
        vmulpd  k_w3(%rip), %ymm7, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm8            /* denR */
        vmulpd  k_w3(%rip), %ymm5, %ymm9
        vmulpd  k_w2(%rip), %ymm6, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vmulpd  k_w1(%rip), %ymm7, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9           /* denL */

        /* right face candidates */
        vmulpd  k_2(%rip), %ymm0, %ymm10
        vmulpd  k_7(%rip), %ymm1, %ymm11
        vsubpd  %ymm11, %ymm10, %ymm10
        vmulpd  k_11(%rip), %ymm2, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        vdivpd  k_6(%rip), %ymm10, %ymm10      /* (2s0-7s1+11s2)/6 */
        vmulpd  k_5(%rip), %ymm2, %ymm11
        vsubpd  %ymm1, %ymm11, %ymm11
        vmulpd  k_2(%rip), %ymm3, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  k_6(%rip), %ymm11, %ymm11      /* (-s1+5s2+2s3)/6 */
        vmulpd  k_2(%rip), %ymm2, %ymm12
        vmulpd  k_5(%rip), %ymm3, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vsubpd  %ymm4, %ymm12, %ymm12
        vdivpd  k_6(%rip), %ymm12, %ymm12      /* (2s2+5s3-s4)/6 */

        /* numR = .1c1*q1 + .6c2*q2 + .3c3*q3 */
        vmulpd  k_w1(%rip), %ymm5, %ymm13
        vmulpd  %ymm10, %ymm13, %ymm13
        vmulpd  k_w2(%rip), %ymm6, %ymm14
        vmulpd  %ymm11, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmulpd  k_w3(%rip), %ymm7, %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13

        /* value_R = numR/denR ; mix with s2 */
        vdivpd  %ymm8, %ymm13, %ymm13
        vbroadcastsd 0x1D8(%rsp), %ymm15
        vmulpd  %ymm15, %ymm13, %ymm13
        vbroadcastsd 0x1D0(%rsp), %ymm15
        vmulpd  %ymm2, %ymm15, %ymm15
        vaddpd  %ymm15, %ymm13, %ymm13
        vmovupd %ymm13, 0x40+\voff(%rsp)

        /* left face candidates */
        vmulpd  k_5(%rip), %ymm1, %ymm10
        vsubpd  %ymm0, %ymm10, %ymm10
        vmulpd  k_2(%rip), %ymm2, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        vdivpd  k_6(%rip), %ymm10, %ymm10      /* (-s0+5s1+2s2)/6 */
        vmulpd  k_2(%rip), %ymm1, %ymm11
        vmulpd  k_5(%rip), %ymm2, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vsubpd  %ymm3, %ymm11, %ymm11
        vdivpd  k_6(%rip), %ymm11, %ymm11      /* (2s1+5s2-s3)/6 */
        vmulpd  k_11(%rip), %ymm2, %ymm12
        vmulpd  k_7(%rip), %ymm3, %ymm13
        vsubpd  %ymm13, %ymm12, %ymm12
        vmulpd  k_2(%rip), %ymm4, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  k_6(%rip), %ymm12, %ymm12      /* (11s2-7s3+2s4)/6 */

        /* numL = .3c1*q1 + .6c2*q2 + .1c3*q3 */
        vmulpd  k_w3(%rip), %ymm5, %ymm13
        vmulpd  %ymm10, %ymm13, %ymm13
        vmulpd  k_w2(%rip), %ymm6, %ymm14
        vmulpd  %ymm11, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmulpd  k_w1(%rip), %ymm7, %ymm14
        vmulpd  %ymm12, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13

        /* value_L = numL/denL ; mix with s2 */
        vdivpd  %ymm9, %ymm13, %ymm13
        vbroadcastsd 0x1D8(%rsp), %ymm14
        vmulpd  %ymm14, %ymm13, %ymm13
        vbroadcastsd 0x1D0(%rsp), %ymm14
        vmulpd  %ymm2, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmovupd %ymm13, 0x00+\voff(%rsp)
        .endm

/*
 * EXTR voff :  if (R-s2)*(s2-L) <= 0 both become s2
 */
        .macro  EXTR voff
        vmovupd 0x40+\voff(%rsp), %ymm0        /* R */
        vmovupd 0x00+\voff(%rsp), %ymm1        /* L */
        vmovupd \voff(%rbp), %ymm2             /* s2 */
        vsubpd  %ymm2, %ymm0, %ymm3            /* R - s2 */
        vsubpd  %ymm1, %ymm2, %ymm4            /* s2 - L */
        vmulpd  %ymm4, %ymm3, %ymm3
        vcmppd  $2, k_zero(%rip), %ymm3, %ymm5 /* mask = product <= 0 */
        vandpd  %ymm5, %ymm2, %ymm6
        vandnpd %ymm0, %ymm5, %ymm7
        vorpd   %ymm7, %ymm6, %ymm0            /* new R */
        vandpd  %ymm5, %ymm2, %ymm6
        vandnpd %ymm1, %ymm5, %ymm7
        vorpd   %ymm7, %ymm6, %ymm1            /* new L */
        vmovupd %ymm0, 0x40+\voff(%rsp)
        vmovupd %ymm1, 0x00+\voff(%rsp)
        .endm

/*
 * SIDE st,u,f,a : build a, U[5] and F[5] from a state buffer
 *                 (state = density,u,v,w,p,gamma,e) at rsp+st .
 */
        .macro  SIDE st, u, f, a
        movsd   \st+0(%rsp), %xmm0             /* density */
        movsd   \st+8(%rsp), %xmm1             /* u */
        movsd   \st+16(%rsp), %xmm2            /* v */
        movsd   \st+24(%rsp), %xmm3            /* w */
        movsd   \st+32(%rsp), %xmm4            /* p */
        movsd   \st+40(%rsp), %xmm5            /* gamma */
        movsd   \st+48(%rsp), %xmm6            /* e */
        /* t = u*u + v*v + w*w */
        movsd   %xmm1, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        /* E = (0.5*density)*t + e */
        movsd   %xmm0, %xmm8
        mulsd   L_half(%rip), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm6, %xmm8
        /* a = sqrt(gamma*p/density) */
        movsd   %xmm5, %xmm9
        mulsd   %xmm4, %xmm9
        divsd   %xmm0, %xmm9
        sqrtsd  %xmm9, %xmm9
        movsd   %xmm9, \a(%rsp)
        /* U */
        movsd   %xmm0, \u+0(%rsp)
        movsd   %xmm0, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, \u+8(%rsp)
        movsd   %xmm0, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, \u+16(%rsp)
        movsd   %xmm0, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, \u+24(%rsp)
        movsd   %xmm8, \u+32(%rsp)
        /* F */
        movsd   \u+8(%rsp), %xmm11
        movsd   %xmm11, \f+0(%rsp)
        movsd   %xmm11, %xmm12
        mulsd   %xmm1, %xmm12
        addsd   %xmm4, %xmm12
        movsd   %xmm12, \f+8(%rsp)
        movsd   %xmm11, %xmm12
        mulsd   %xmm2, %xmm12
        movsd   %xmm12, \f+16(%rsp)
        movsd   %xmm11, %xmm12
        mulsd   %xmm3, %xmm12
        movsd   %xmm12, \f+24(%rsp)
        movsd   %xmm8, %xmm12
        addsd   %xmm4, %xmm12
        mulsd   %xmm1, %xmm12
        movsd   %xmm12, \f+32(%rsp)
        .endm

/*
 * HLLITEM off : one component of the HLL (hybrid) flux
 */
        .macro  HLLITEM off
        movsd   0xF0+\off(%rsp), %xmm3
        mulsd   %xmm2, %xmm3                   /* SR*FL_i */
        movsd   0x148+\off(%rsp), %xmm4
        mulsd   %xmm0, %xmm4                   /* SL*FR_i */
        subsd   %xmm4, %xmm3
        movsd   0x120+\off(%rsp), %xmm4
        subsd   0xC8+\off(%rsp), %xmm4         /* UR_i - UL_i */
        mulsd   %xmm6, %xmm4
        addsd   %xmm4, %xmm3
        divsd   %xmm7, %xmm3
        movsd   %xmm3, 0x170+\off(%rsp)
        .endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
        .align  16
ni_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $0x200, %rsp

        mov     %rdi, %r12                      /* n */
        mov     %rsi, %r14                      /* q */
        mov     %rdx, %r15                      /* shock */
        mov     %rcx, %r13                      /* hybrid */
        mov     %r8, %rbx                       /* flux */

        movsd   %xmm0, 0x1B0(%rsp)              /* tiny */
        movsd   %xmm1, 0x1B8(%rsp)              /* smalldens */
        movsd   %xmm2, 0x1C0(%rsp)              /* smallpres */
        movsd   %xmm3, 0x1C8(%rsp)              /* cvisc */

        lea     112(%r14), %rbp                 /* s2 ptr of cell c (-1) */
        lea     -40(%rbx), %r8                  /* flux ptr of face c */
        lea     -8(%r15), %r9                   /* shock ptr of face c */
        mov     $-1, %r10                       /* c */

/* ------------------------------------------------------------------ */
.Lcell:
        /* ---------- 1. flattening coefficient ---------- */
        movsd   88(%rbp), %xmm0                 /* p[c+1] */
        subsd   -24(%rbp), %xmm0                /* - p[c-1] */
        andpd   L_absmask(%rip), %xmm0          /* d */
        movsd   144(%rbp), %xmm1                /* p[c+2] */
        subsd   -80(%rbp), %xmm1                /* - p[c-2] */
        andpd   L_absmask(%rip), %xmm1
        maxsd   L_1e99(%rip), %xmm1             /* max(dd,1e-99) */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2                    /* b */
        movsd   32(%rbp), %xmm3                 /* pressure[c] */
        mulsd   40(%rbp), %xmm3                 /* gamma[c]*p */
        divsd   %xmm3, %xmm0                    /* z */

        movsd   8(%rbp), %xmm3                  /* u[c] */
        comisd  64(%rbp), %xmm3                 /* u[c] ? u[c+1] */
        jbe     .Lflat_1                        /* -> coefficient 1 */
        movsd   L_085(%rip), %xmm3
        subsd   %xmm2, %xmm3
        divsd   L_010(%rip), %xmm3
        maxsd   L_zero(%rip), %xmm3
        minsd   L_one(%rip), %xmm3              /* clamped A */
        movsd   L_075(%rip), %xmm4
        subsd   %xmm0, %xmm4
        divsd   L_050(%rip), %xmm4
        minsd   L_one(%rip), %xmm4              /* B capped at 1 */
        maxsd   %xmm4, %xmm3
        minsd   L_one(%rip), %xmm3
        jmp     .Lflat_done
.Lflat_1:
        movsd   L_one(%rip), %xmm3
.Lflat_done:
        movsd   %xmm3, 0x1D8(%rsp)              /* coefficient */
        movsd   L_one(%rip), %xmm4
        subsd   %xmm3, %xmm4
        movsd   %xmm4, 0x1D0(%rsp)              /* 1 - coefficient */

        /* ---------- 2. reconstruction ---------- */
        WENOV   0
        WENOV   24
        EXTR    0
        EXTR    24

        /* floor the density and the pressure of both face states */
        movsd   0x1B8(%rsp), %xmm0              /* smalldens */
        movsd   0x40(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x40(%rsp)
        movsd   0x00(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x00(%rsp)
        movsd   0x1C0(%rsp), %xmm0              /* smallpres */
        movsd   0x60(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x60(%rsp)
        movsd   0x20(%rsp), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0x20(%rsp)

        test    %r10, %r10
        js      .Lnoface                        /* c == -1 : no face yet */

        /* ---------- 3. Riemann solver at face f = c ---------- */
        movsd   0x1B0(%rsp), %xmm0              /* tiny */
        movsd   0x80(%rsp), %xmm1
        minsd   0x00(%rsp), %xmm1               /* rhoL, rhoR */
        movsd   0xA0(%rsp), %xmm2
        minsd   0x20(%rsp), %xmm2               /* pL, pR */
        minsd   %xmm2, %xmm1
        comisd  %xmm0, %xmm1                    /* min ? tiny */
        jb      .Lzero_flux

        SIDE    0x80, 0xC8, 0xF0, 0xC0          /* left  (R of cell f-1) */
        SIDE    0x00, 0x120, 0x148, 0x118       /* right (L of cell f  ) */

        /* SL = min(uL-aL, uR-aR) , SR = max(uL+aL, uR+aR) */
        movsd   0x88(%rsp), %xmm0               /* uL */
        subsd   0xC0(%rsp), %xmm0               /* uL - aL */
        movsd   0x08(%rsp), %xmm1               /* uR */
        subsd   0x118(%rsp), %xmm1              /* uR - aR */
        minsd   %xmm1, %xmm0                    /* SL */
        movsd   0x88(%rsp), %xmm2
        addsd   0xC0(%rsp), %xmm2               /* uL + aL */
        movsd   0x08(%rsp), %xmm3
        addsd   0x118(%rsp), %xmm3              /* uR + aR */
        maxsd   %xmm3, %xmm2                    /* SR */

        test    %r13, %r13                      /* hybrid ? */
        jz      .Lstd
        mov     (%r9), %rdx                     /* shock[f-1] */
        or      8(%r9), %rdx                    /* or shock[f] */
        jz      .Lstd

        /* ----- hybrid shifter ----- */
        xorpd   %xmm4, %xmm4
        comisd  %xmm4, %xmm0                   /* SL ? 0 */
        jbe     .Lhyb_a                        /* not (SL > 0) */
        vmovupd 0xF0(%rsp), %ymm0
        vmovupd %ymm0, 0x170(%rsp)
        movsd   0x110(%rsp), %xmm0
        movsd   %xmm0, 0x190(%rsp)
        jmp     .Lvisc
.Lhyb_a:
        comisd  %xmm4, %xmm2                   /* SR ? 0 */
        jb      .LtakeFR
        /* hybrid HLL form */
        movsd   %xmm2, %xmm6
        mulsd   %xmm0, %xmm6                   /* SR*SL */
        movsd   %xmm2, %xmm7
        subsd   %xmm0, %xmm7                   /* SR - SL */
        HLLITEM 0
        HLLITEM 8
        HLLITEM 16
        HLLITEM 24
        HLLITEM 32
        jmp     .Lvisc

.Lstd:
        /* ----- standard solver ----- */
        xorpd   %xmm4, %xmm4
        comisd  %xmm4, %xmm0
        jae     .LtakeFL                        /* SL >= 0 */
        comisd  %xmm4, %xmm2
        jb      .LtakeFR                        /* SR < 0 */

        /* HLLC */
        movsd   0x80(%rsp), %xmm3              /* rhoL */
        movsd   %xmm0, %xmm4
        subsd   0x88(%rsp), %xmm4
        mulsd   %xmm3, %xmm4                    /* mL */
        movsd   0x00(%rsp), %xmm3              /* rhoR */
        movsd   %xmm2, %xmm5
        subsd   0x08(%rsp), %xmm5
        mulsd   %xmm3, %xmm5                    /* mR */
        movsd   %xmm5, %xmm3
        mulsd   0x08(%rsp), %xmm3              /* mR*uR */
        movsd   %xmm4, %xmm6
        mulsd   0x88(%rsp), %xmm6              /* mL*uL */
        subsd   %xmm6, %xmm3
        addsd   0xA0(%rsp), %xmm3              /* + pL */
        subsd   0x20(%rsp), %xmm3              /* - pR */
        movsd   %xmm5, %xmm6
        subsd   %xmm4, %xmm6                   /* mR - mL */
        divsd   %xmm6, %xmm3                    /* qs */
        movsd   %xmm3, 0x1A0(%rsp)
        movsd   %xmm3, %xmm6
        subsd   0x88(%rsp), %xmm6              /* qs - uL */
        mulsd   %xmm4, %xmm6
        addsd   0xA0(%rsp), %xmm6              /* ps */
        movsd   %xmm6, 0x1A8(%rsp)

        xorpd   %xmm7, %xmm7
        comisd  %xmm7, %xmm3                   /* qs ? 0 */
        jb      .Lstar_right
        lea     0x80(%rsp), %rsi                /* state (left) */
        lea     0xC8(%rsp), %rdx                /* U      */
        lea     0xF0(%rsp), %rcx                /* F      */
        movsd   %xmm0, %xmm1                    /* S = SL */
        jmp     .Lstar
.Lstar_right:
        lea     0x00(%rsp), %rsi
        lea     0x120(%rsp), %rdx
        lea     0x148(%rsp), %rcx
        movsd   %xmm2, %xmm1                    /* S = SR */
.Lstar:
        movsd   8(%rsi), %xmm3                  /* u */
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5                    /* k = S - u */
        movsd   %xmm1, %xmm6
        subsd   0x1A0(%rsp), %xmm6              /* d = S - qs */
        movsd   0(%rsi), %xmm7
        mulsd   %xmm5, %xmm7                    /* density*k */
        divsd   %xmm6, %xmm7                    /* scale = density*k/d */
        movsd   32(%rdx), %xmm8                 /* E */
        mulsd   %xmm5, %xmm8                    /* E*k */
        movsd   0x1A8(%rsp), %xmm9              /* ps */
        mulsd   0x1A0(%rsp), %xmm9
        addsd   %xmm9, %xmm8
        movsd   32(%rsi), %xmm9                 /* p */
        mulsd   %xmm3, %xmm9
        subsd   %xmm9, %xmm8
        divsd   %xmm6, %xmm8                    /* star energy */

        movsd   %xmm7, %xmm9
        subsd   0(%rdx), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   0(%rcx), %xmm9
        movsd   %xmm9, 0x170(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   0x1A0(%rsp), %xmm9
        subsd   8(%rdx), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   8(%rcx), %xmm9
        movsd   %xmm9, 0x178(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   16(%rsi), %xmm9
        subsd   16(%rdx), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   16(%rcx), %xmm9
        movsd   %xmm9, 0x180(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   24(%rsi), %xmm9
        subsd   24(%rdx), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   24(%rcx), %xmm9
        movsd   %xmm9, 0x188(%rsp)
        movsd   %xmm8, %xmm9
        subsd   32(%rdx), %xmm9
        mulsd   %xmm1, %xmm9
        addsd   32(%rcx), %xmm9
        movsd   %xmm9, 0x190(%rsp)
        jmp     .Lvisc

.LtakeFL:
        vmovupd 0xF0(%rsp), %ymm0
        vmovupd %ymm0, 0x170(%rsp)
        movsd   0x110(%rsp), %xmm0
        movsd   %xmm0, 0x190(%rsp)
        jmp     .Lvisc
.LtakeFR:
        vmovupd 0x148(%rsp), %ymm0
        vmovupd %ymm0, 0x170(%rsp)
        movsd   0x168(%rsp), %xmm0
        movsd   %xmm0, 0x190(%rsp)
        jmp     .Lvisc

.Lzero_flux:
        vpxor   %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, 0x170(%rsp)
        vmovsd  %xmm0, 0x190(%rsp)

        /* ---------- 4. artificial viscosity ---------- */
.Lvisc:
        movsd   0x1C8(%rsp), %xmm0              /* cvisc */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      .Lstore_flux                    /* cvisc == 0 */
        movsd   -48(%rbp), %xmm1                /* uA (cell f-1) */
        subsd   8(%rbp), %xmm1                  /* uA - uB */
        maxsd   L_zero(%rip), %xmm1
        mulsd   %xmm0, %xmm1                    /* nu */

        movsd   -56(%rbp), %xmm2
        subsd   0(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x170(%rsp), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 0x170(%rsp)

        movsd   -56(%rbp), %xmm2
        mulsd   -48(%rbp), %xmm2
        movsd   0(%rbp), %xmm3
        mulsd   8(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x178(%rsp), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 0x178(%rsp)

        movsd   -56(%rbp), %xmm2
        mulsd   -40(%rbp), %xmm2
        movsd   0(%rbp), %xmm3
        mulsd   16(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x180(%rsp), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 0x180(%rsp)

        movsd   -56(%rbp), %xmm2
        mulsd   -32(%rbp), %xmm2
        movsd   0(%rbp), %xmm3
        mulsd   24(%rbp), %xmm3
        subsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        movsd   0x188(%rsp), %xmm3
        addsd   %xmm2, %xmm3
        movsd   %xmm3, 0x188(%rsp)

        movsd   -48(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   -40(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2                    /* tA */
        movsd   -56(%rbp), %xmm3
        mulsd   %xmm2, %xmm3
        mulsd   L_half(%rip), %xmm3
        addsd   -8(%rbp), %xmm3                 /* EA */

        movsd   8(%rbp), %xmm4
        mulsd   %xmm4, %xmm4
        movsd   16(%rbp), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4
        movsd   24(%rbp), %xmm5
        mulsd   %xmm5, %xmm5
        addsd   %xmm5, %xmm4                    /* tB */
        movsd   0(%rbp), %xmm5
        mulsd   %xmm4, %xmm5
        mulsd   L_half(%rip), %xmm5
        addsd   48(%rbp), %xmm5                 /* EB */
        subsd   %xmm5, %xmm3
        mulsd   %xmm1, %xmm3
        movsd   0x190(%rsp), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, 0x190(%rsp)

        /* ---------- output ---------- */
.Lstore_flux:
        vmovupd 0x170(%rsp), %ymm0
        vmovupd %ymm0, (%r8)
        movsd   0x190(%rsp), %xmm0
        movsd   %xmm0, 32(%r8)

.Lnoface:
        /* keep the right face state of cell c for the next face */
        vmovupd 0x40(%rsp), %ymm0
        vmovupd %ymm0, 0x80(%rsp)
        vmovupd 0x58(%rsp), %ymm1
        vmovupd %ymm1, 0x98(%rsp)
        movsd   0x70(%rsp), %xmm2
        movsd   %xmm2, 0xB0(%rsp)

        add     $56, %rbp
        add     $40, %r8
        add     $8, %r9
        inc     %r10
        cmp     %r12, %r10
        jle     .Lcell

        add     $0x200, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ------------------------------------------------------------------ */
        .section .rodata
        .align 32
k_one:          .double 1,1,1,1
k_2:            .double 2,2,2,2
k_3:            .double 3,3,3,3
k_4:            .double 4,4,4,4
k_5:            .double 5,5,5,5
k_6:            .double 6,6,6,6
k_7:            .double 7,7,7,7
k_11:           .double 11,11,11,11
k_1312:         .double 1.0833333333333333333,1.0833333333333333333
                .double 1.0833333333333333333,1.0833333333333333333
k_quart:        .double 0.25,0.25,0.25,0.25
k_w1:           .double 0.1,0.1,0.1,0.1
k_w2:           .double 0.6,0.6,0.6,0.6
k_w3:           .double 0.3,0.3,0.3,0.3
k_eps36:        .double 1e-36,1e-36,1e-36,1e-36
k_abs:          .quad 0x7fffffffffffffff,0x7fffffffffffffff
                .quad 0x7fffffffffffffff,0x7fffffffffffffff
k_zero:         .quad 0,0,0,0

        .align 16
L_absmask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
L_zero:         .double 0.0
L_one:          .double 1.0
L_half:         .double 0.5
L_085:          .double 0.85
L_010:          .double 0.10
L_075:          .double 0.75
L_050:          .double 0.50
L_1e99:         .double 1e-99
