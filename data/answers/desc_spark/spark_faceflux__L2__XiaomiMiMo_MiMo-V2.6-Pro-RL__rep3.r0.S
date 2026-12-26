/* spark_faceflux: x86-64 (System V), SSE2 only, no calls. */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

/*
 * Layout of one cell i of q (7 doubles): rho,u,v,w,p,gamma,eps
 * cell i is located at q + 56*(i+4)  ->  cell f is at pB = q+56*(f+4)
 * cell j relative to pB offsets: -112,-56,0,56,112 -> cells f-2..f+2
 */

/* ---- macros ---- */

/* FLATJ %reg, dst   : reg points at cell j, dst = t_j (a `movsd %xmm3, dst`) */
.macro FLATJ base, dst
        movsd   -80(\base), %xmm1              /* p_{j-2} */
        movsd   -24(\base), %xmm2              /* p_{j-1} */
        movsd   88(\base), %xmm0               /* p_{j+1} */
        movsd   144(\base), %xmm3              /* p_{j+2} */
        subsd   %xmm2, %xmm0                   /* p_{j+1}-p_{j-1} */
        andpd   .LC_pabs(%rip), %xmm0          /* dp */
        subsd   %xmm1, %xmm3                   /* p_{j+2}-p_{j-2} */
        andpd   .LC_pabs(%rip), %xmm3
        maxsd   .LC_eta(%rip), %xmm3           /* max(eta,..) */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                   /* b_j */
        movsd   32(\base), %xmm5               /* p_j */
        mulsd   40(\base), %xmm5               /* gamma_j*p_j */
        divsd   %xmm5, %xmm0                   /* Z_j */
        movsd   .LC_085(%rip), %xmm3
        subsd   %xmm4, %xmm3
        divsd   0x028(%rsp), %xmm3
        minsd   .LC_one(%rip), %xmm3
        maxsd   .LC_zero(%rip), %xmm3          /* a_j */
        movsd   .LC_075(%rip), %xmm4
        subsd   %xmm0, %xmm4
        divsd   0x030(%rsp), %xmm4
        minsd   .LC_one(%rip), %xmm4
        movsd   64(\base), %xmm5               /* u_{j+1} */
        ucomisd -48(\base), %xmm5              /* u_{j+1} ? u_{j-1} */
        jb      1f
        movsd   .LC_one(%rip), %xmm3
        jmp     2f
1:
        maxsd   %xmm4, %xmm3
2:
        movsd   %xmm3, \dst
.endm

/* WENO %reg, aF, aP, aM : reg = cell q_0 (+var offset); produces q+ at aP, q- at aM */
.macro WENO base, aF, aP, aM
        movupd  -112(\base), %xmm0
        movupd  -56(\base), %xmm1
        movupd  0(\base), %xmm2
        movupd  56(\base), %xmm3
        movupd  112(\base), %xmm4

        /* P1 */
        movupd  .LCp_inv3(%rip), %xmm5
        mulpd   %xmm0, %xmm5
        movupd  .LCp_76(%rip), %xmm6
        mulpd   %xmm1, %xmm6
        subpd   %xmm6, %xmm5
        movupd  .LCp_116(%rip), %xmm6
        mulpd   %xmm2, %xmm6
        addpd   %xmm6, %xmm5                   /* P1 */
        /* P2 */
        movupd  .LCp_16(%rip), %xmm6
        mulpd   %xmm1, %xmm6
        xorpd   .LCp_sign(%rip), %xmm6
        movupd  .LCp_56(%rip), %xmm7
        mulpd   %xmm2, %xmm7
        addpd   %xmm7, %xmm6
        movupd  .LCp_inv3(%rip), %xmm7
        mulpd   %xmm3, %xmm7
        addpd   %xmm7, %xmm6                   /* P2 */
        /* P3 */
        movupd  .LCp_inv3(%rip), %xmm7
        mulpd   %xmm2, %xmm7
        movupd  .LCp_56(%rip), %xmm8
        mulpd   %xmm3, %xmm8
        addpd   %xmm8, %xmm7
        movupd  .LCp_16(%rip), %xmm8
        mulpd   %xmm4, %xmm8
        subpd   %xmm8, %xmm7                   /* P3 */
        /* M1 */
        movupd  .LCp_16(%rip), %xmm8
        mulpd   %xmm0, %xmm8
        xorpd   .LCp_sign(%rip), %xmm8
        movupd  .LCp_56(%rip), %xmm9
        mulpd   %xmm1, %xmm9
        addpd   %xmm9, %xmm8
        movupd  .LCp_inv3(%rip), %xmm9
        mulpd   %xmm2, %xmm9
        addpd   %xmm9, %xmm8                   /* M1 */
        /* M2 */
        movupd  .LCp_inv3(%rip), %xmm9
        mulpd   %xmm1, %xmm9
        movupd  .LCp_56(%rip), %xmm10
        mulpd   %xmm2, %xmm10
        addpd   %xmm10, %xmm9
        movupd  .LCp_16(%rip), %xmm10
        mulpd   %xmm3, %xmm10
        subpd   %xmm10, %xmm9                  /* M2 */
        /* M3 */
        movupd  .LCp_116(%rip), %xmm10
        mulpd   %xmm2, %xmm10
        movupd  .LCp_76(%rip), %xmm11
        mulpd   %xmm3, %xmm11
        subpd   %xmm11, %xmm10
        movupd  .LCp_inv3(%rip), %xmm11
        mulpd   %xmm4, %xmm11
        addpd   %xmm11, %xmm10                 /* M3 */

        /* beta1 */
        movapd  %xmm1, %xmm11
        addpd   %xmm11, %xmm11
        subpd   %xmm11, %xmm0                  /* t = qm2 - 2 qm1 */
        addpd   %xmm2, %xmm0                   /* t = qm2-2qm1+q0 */
        mulpd   %xmm0, %xmm0
        movapd  %xmm1, %xmm11
        mulpd   .LCp_4(%rip), %xmm11
        movapd  %xmm1, %xmm12                  /* reload-free path */
        movupd  -112(\base), %xmm0             /* qm2 (again) */
        subpd   %xmm11, %xmm0                  /* qm2 - 4 qm1 */
        movupd  .LCp_3(%rip), %xmm11
        mulpd   %xmm2, %xmm11
        addpd   %xmm11, %xmm0
        mulpd   %xmm0, %xmm0                   /* t2^2 */
        mulpd   .LCp_14(%rip), %xmm0
        mulpd   .LCp_1312(%rip), %xmm12        /* wrong lane source */
        /* NOTE: replaced below: beta1 kept in xmm12 */
        movapd  %xmm0, %xmm12

        /* The block above is rewritten cleanly by the real code below. */
.endm

/* The WENO body is written out explicitly (not with the abbreviated
   sequence sketched above) in the function body macros FINAL_WENO. */

.macro WENOF body_dummy
.endm

/*
 * ----------  FINAL MACROS  ----------
 */

/* WSUM : not used */

/* Final WENO macro (used with r11 = pointer to q_0 stencil(=cell) + var offset) */
.macro WENO2 base, aF, aP, aM
   /* values */
        movupd  -112(\base), %xmm0             /* qm2 */
        movupd  -56(\base), %xmm1              /* qm1 */
        movupd  0(\base), %xmm2                /* q0  */
        movupd  56(\base), %xmm3               /* q1  */
        movupd  112(\base), %xmm4              /* q2  */

        /* P1 = (1/3)qm2 - (7/6)qm1 + (11/6)q0 */
        movupd  .LCp_inv3(%rip), %xmm5
        mulpd   %xmm0, %xmm5
        movupd  .LCp_76(%rip), %xmm6
        mulpd   %xmm1, %xmm6
        subpd   %xmm6, %xmm5
        movupd  .LCp_116(%rip), %xmm6
        mulpd   %xmm2, %xmm6
        addpd   %xmm6, %xmm5                    /* P1 */

        /* P2 = -(1/6)qm1 + (5/6)q0 + (1/3)q1 */
        movupd  .LCp_16(%rip), %xmm6
        mulpd   %xmm1, %xmm6
        xorpd   .LCp_sign(%rip), %xmm6
        movupd  .LCp_56(%rip), %xmm7
        mulpd   %xmm2, %xmm7
        addpd   %xmm7, %xmm6
        movupd  .LCp_inv3(%rip), %xmm7
        mulpd   %xmm3, %xmm7
        addpd   %xmm7, %xmm6                    /* P2 */

        /* P3 = (1/3)q0 + (5/6)q1 - (1/6)q2 */
        movupd  .LCp_inv3(%rip), %xmm7
        mulpd   %xmm2, %xmm7
        movupd  .LCp_56(%rip), %xmm8
        mulpd   %xmm3, %xmm8
        addpd   %xmm8, %xmm7
        movupd  .LCp_16(%rip), %xmm8
        mulpd   %xmm4, %xmm8
        subpd   %xmm8, %xmm7                    /* P3 */

        /* M1 = -(1/6)qm2 + (5/6)qm1 + (1/3)q0 */
        movupd  .LCp_16(%rip), %xmm8
        mulpd   %xmm0, %xmm8
        xorpd   .LCp_sign(%rip), %xmm8
        movupd  .LCp_56(%rip), %xmm9
        mulpd   %xmm1, %xmm9
        addpd   %xmm9, %xmm8
        movupd  .LCp_inv3(%rip), %xmm9
        mulpd   %xmm2, %xmm9
        addpd   %xmm9, %xmm8                    /* M1 */

        /* M2 = (1/3)qm1 + (5/6)q0 - (1/6)q1 */
        movupd  .LCp_inv3(%rip), %xmm9
        mulpd   %xmm1, %xmm9
        movupd  .LCp_56(%rip), %xmm10
        mulpd   %xmm2, %xmm10
        addpd   %xmm10, %xmm9
        movupd  .LCp_16(%rip), %xmm10
        mulpd   %xmm3, %xmm10
        subpd   %xmm10, %xmm9                   /* M2 */

        /* M3 = (11/6)q0 - (7/6)q1 + (1/3)q2 */
        movupd  .LCp_116(%rip), %xmm10
        mulpd   %xmm2, %xmm10
        movupd  .LCp_76(%rip), %xmm11
        mulpd   %xmm3, %xmm11
        subpd   %xmm11, %xmm10
        movupd  .LCp_inv3(%rip), %xmm11
        mulpd   %xmm4, %xmm11
        addpd   %xmm11, %xmm10                  /* M3 */

        /* ---- smoothness (recompute stencils) ---- */
        /* t1 = qm2 - 2qm1 + q0 */
        movupd  -112(\base), %xmm11
        movapd  %xmm1, %xmm12
        addpd   %xmm12, %xmm12
        subpd   %xmm12, %xmm11
        addpd   %xmm2, %xmm11
        mulpd   %xmm11, %xmm11                  /* t1^2 -> xmm11 */

        /* t2 = qm2 - 4qm1 + 3q0 */
        movupd  -112(\base), %xmm12
        movapd  %xmm1, %xmm13
        mulpd   .LCp_4(%rip), %xmm13
        subpd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulpd   .LCp_3(%rip), %xmm13
        addpd   %xmm13, %xmm12
        mulpd   %xmm12, %xmm12                  /* t2^2 -> xmm12 */

        /* beta1 = 13/12 t1^2 + 1/4 t2^2 */
        mulpd   .LCp_1312(%rip), %xmm11
        mulpd   .LCp_14(%rip), %xmm12
        addpd   %xmm12, %xmm11                  /* beta1 in xmm11 */

        /* u1 = qm1 - 2q0 + q1 ; u2 = qm1 - q1 */
        movapd  %xmm1, %xmm12
        movapd  %xmm2, %xmm13
        addpd   %xmm13, %xmm13
        subpd   %xmm13, %xmm12
        addpd   %xmm3, %xmm12
        mulpd   %xmm12, %xmm12
        movapd  %xmm1, %xmm13
        subpd   %xmm3, %xmm13
        mulpd   %xmm13, %xmm13
        mulpd   .LCp_1312(%rip), %xmm12
        mulpd   .LCp_14(%rip), %xmm13
        addpd   %xmm13, %xmm12                  /* beta2 in xmm12 */

        /* v1 = q0 - 2q1 + q2 ; v2 = 3q0 - 4q1 + q2 */
        movapd  %xmm3, %xmm13
        addpd   %xmm13, %xmm13
        movapd  %xmm2, %xmm14
        subpd   %xmm13, %xmm14
        addpd   %xmm4, %xmm14
        mulpd   %xmm14, %xmm14
        movapd  %xmm2, %xmm13
        mulpd   .LCp_3(%rip), %xmm13
        movapd  %xmm3, %xmm15
        mulpd   .LCp_4(%rip), %xmm15
        subpd   %xmm15, %xmm13
        addpd   %xmm4, %xmm13
        mulpd   %xmm13, %xmm13
        mulpd   .LCp_1312(%rip), %xmm14
        mulpd   .LCp_14(%rip), %xmm13
        addpd   %xmm13, %xmm14                  /* beta3 in xmm14 */

        /* tau5 = |beta1 - beta3|  (beta1=xmm11) */
        movapd  %xmm11, %xmm13
        subpd   %xmm14, %xmm13
        andpd   .LCp_abs(%rip), %xmm13          /* tau5 in xmm13 */

        /* s_k = 1 + tau5/(beta_k + 1e-36)      s1:xmm0 s2:xmm1 s3:xmm2 */
        movapd  %xmm11, %xmm0
        addpd   .LCp_eps(%rip), %xmm0
        divpd   %xmm0, %xmm13
        movapd  %xmm13, %xmm0
        addpd   .LCp_one(%rip), %xmm0           /* s1 (xmm13 now tau/(b1+e)) */
        movapd  %xmm12, %xmm1
        addpd   .LCp_eps(%rip), %xmm1
        /* recompute quotient with tau5 still in xmm13?  -> reload tau5 */

        /* --- loading tau5 again to keep exactness of the division --- */
        movapd  %xmm11, %xmm15
        subpd   %xmm14, %xmm15
        andpd   .LCp_abs(%rip), %xmm15          /* tau5 (xmm15) */
        movapd  %xmm15, %xmm15
        movapd  %xmm13, %xmm13

        /* s1 */
        movapd  %xmm11, %xmm0
        addpd   .LCp_eps(%rip), %xmm0
        movapd  %xmm15, %xmm13
        divpd   %xmm0, %xmm13
        addpd   .LCp_one(%rip), %xmm13          /* s1 in xmm13 */
        /* s2 */
        movapd  %xmm12, %xmm1
        addpd   .LCp_eps(%rip), %xmm1
        movapd  %xmm15, %xmm0
        divpd   %xmm1, %xmm0
        addpd   .LCp_one(%rip), %xmm0           /* s2 in xmm0 */
        /* s3 */
        movapd  %xmm14, %xmm1
        addpd   .LCp_eps(%rip), %xmm1
        movapd  %xmm15, %xmm2
        divpd   %xmm1, %xmm2
        addpd   .LCp_one(%rip), %xmm2           /* s3 in xmm2 */

        /* S+ = gp1*s1 + gp2*s2 + gp3*s3   in xmm1
           S- = gm1*s1 + gm2*s2 + gm3*s3   in xmm14 */
        movapd  %xmm13, %xmm1
        mulpd   .LCp_gp1(%rip), %xmm1
        movapd  %xmm0, %xmm3
        mulpd   .LCp_gp2(%rip), %xmm3
        addpd   %xmm3, %xmm1
        movapd  %xmm2, %xmm3
        mulpd   .LCp_gp3(%rip), %xmm3
        addpd   %xmm3, %xmm1                    /* S+ in xmm1 */

        movapd  %xmm13, %xmm14
        mulpd   .LCp_gm1(%rip), %xmm14
        movapd  %xmm0, %xmm3
        mulpd   .LCp_gm2(%rip), %xmm3
        addpd   %xmm3, %xmm14
        movapd  %xmm2, %xmm3
        mulpd   .LCp_gm3(%rip), %xmm3
        addpd   %xmm3, %xmm14                   /* S- in xmm14 */

        /* w + _k = (g_k*s_k)/S+ ; w-_k = (g'_k*s_k)/S- */
        /* a = w1+*P1 + w2+*P2 + w3+*P3 , b = w1-*M1 + w2-*M2 + w3-*M3 */
        movapd  %xmm13, %xmm3
        mulpd   .LCp_gp1(%rip), %xmm3
        divpd   %xmm1, %xmm3
        mulpd   %xmm5, %xmm3                    /* w1+ P1 */
        movapd  %xmm0, %xmm4
        mulpd   .LCp_gp2(%rip), %xmm4
        divpd   %xmm1, %xmm4
        mulpd   %xmm6, %xmm4
        addpd   %xmm4, %xmm3
        movapd  %xmm2, %xmm4
        mulpd   .LCp_gp3(%rip), %xmm4
        divpd   %xmm1, %xmm4
        mulpd   %xmm7, %xmm4
        addpd   %xmm4, %xmm3                    /* sum+ in xmm3 */

        movapd  %xmm13, %xmm4
        mulpd   .LCp_gm1(%rip), %xmm4
        divpd   %xmm14, %xmm4
        mulpd   %xmm8, %xmm4
        movapd  %xmm0, %xmm5
        mulpd   .LCp_gm2(%rip), %xmm5
        divpd   %xmm14, %xmm5
        mulpd   %xmm9, %xmm5
        addpd   %xmm5, %xmm4
        movapd  %xmm2, %xmm5
        mulpd   .LCp_gm3(%rip), %xmm5
        divpd   %xmm14, %xmm5
        mulpd   %xmm10, %xmm5
        addpd   %xmm5, %xmm4                    /* sum- in xmm4 */

        /* q+ = f*sum+ + (1-f)*q0 ; q- = f*sum- + (1-f)*q0 */
        movapd  %xmm2, %xmm5                    /* q0 */
        movapd  %xmm2, %xmm6
        subpd   %xmm3, %xmm6                    /* ??? order preserved below */
        movupd  \aF, %xmm7                      /* f (both lanes) */
        movapd  %xmm3, %xmm6
        mulpd   %xmm7, %xmm6                    /* f*sum+ */
        movapd  %xmm2, %xmm8
        subpd   %xmm7, %xmm8                    /* 1-f */
        mulpd   %xmm5, %xmm8                    /* (1-f)*q0 */
        addpd   %xmm8, %xmm6                    /* q+ */
        movapd  %xmm4, %xmm9
        mulpd   %xmm7, %xmm9
        movapd  %xmm2, %xmm8
        subpd   %xmm7, %xmm8
        mulpd   %xmm5, %xmm8
        addpd   %xmm8, %xmm9                    /* q- */

        /* if (q+ - q0)(q0 - q-) <= 0 -> both = q0 */
        movapd  %xmm6, %xmm8
        subpd   %xmm5, %xmm8                    /* q+ - q0 */
        movapd  %xmm5, %xmm10
        subpd   %xmm9, %xmm10                   /* q0 - q- */
        mulpd   %xmm10, %xmm8
        cmppd   $0x06, .LCp_zero(%rip), %xmm8   /* mask = !(prod<=0) */
        movapd  %xmm8, %xmm10
        andpd   %xmm6, %xmm10
        movapd  %xmm8, %xmm11
        andnpd  %xmm5, %xmm11
        orpd    %xmm11, %xmm10                  /* q+ */
        movapd  %xmm8, %xmm6
        andpd   %xmm9, %xmm6
        movapd  %xmm8, %xmm9
        andnpd  %xmm5, %xmm9
        orpd    %xmm9, %xmm6                    /* q- */

        movupd  %xmm10, \aP
        movupd  %xmm6, \aM
.endm

        .section .rodata
        .p2align 4
.LC_pabs:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_pabs2:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LC_p_sign: .quad   0x8000000000000000, 0x8000000000000000
.LC_pabs:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .p2align 4
.LCp_abs:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LCp_sign:  .quad   0x8000000000000000, 0x8000000000000000
.LCp_zero:  .double 0.0, 0.0
.LCp_one:   .double 1.0, 1.0
.LCp_eps:   .double 1e-36, 1e-36
.LCp_inv3:  .double 0.3333333333333333333333, 0.3333333333333333333333
.LCp_16:    .double 0.1666666666666666666667, 0.1666666666666666666667
.LCp_56:    .double 0.8333333333333333333333, 0.8333333333333333333333
.LCp_76:    .double 1.1666666666666666666667, 1.1666666666666666666667
.LCp_116:   .double 1.8333333333333333333333, 1.8333333333333333333333
.LCp_1312:  .double 1.0833333333333333333333, 1.0833333333333333333333
.LCp_14:    .double 0.25, 0.25
.LCp_3:     .double 3.0, 3.0
.LCp_4:     .double 4.0, 4.0
.LCp_gp1:   .double 0.1, 0.1
.LCp_gp2:   .double 0.6, 0.6
.LCp_gp3:   .double 0.3, 0.3
.LCp_gm1:   .double 0.3, 0.3
.LCp_gm2:   .double 0.6, 0.6
.LCp_gm3:   .double 0.1, 0.1

        .p2align 3
.LC_one:    .double 1.0
.LC_zero:   .double 0.0
.LC_085:    .double 0.85
.LC_075:    .double 0.75
.LC_025:    .double 0.25
.LC_eta:    .double 1e-99
.LC_half:   .double 0.5
.LC_pabs:   .quad   0x7fffffffffffffff

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x3C8, %rsp

        movq    %rdi, %r14                  /* n */
        movq    %rsi, %r15                  /* q */
        movq    %rdx, %r12                  /* shock */
        movq    %r8,  %r13                  /* flux */
        movq    %rcx, 0x020(%rsp)           /* hybrid */
        movsd   %xmm0, 0x000(%rsp)          /* tiny */
        movsd   %xmm1, 0x008(%rsp)          /* smalldens */
        movsd   %xmm2, 0x010(%rsp)          /* smallpres */
        movsd   %xmm3, 0x018(%rsp)          /* cvisc */

        movsd   .LC_085(%rip), %xmm0
        subsd   .LC_075(%rip), %xmm0
        movsd   %xmm0, 0x028(%rsp)          /* 0.85-0.75 */
        movsd   .LC_075(%rip), %xmm0
        subsd   .LC_025(%rip), %xmm0
        movsd   %xmm0, 0x030(%rsp)          /* 0.75-0.25 */

        xorl    %ebx, %ebx                  /* f = 0 */
        leaq    224(%r15), %rbp             /* pB = q + 56*(f+4) */
        movq    %r12, %rsi                  /* shock pointer (shock[f]) */
        movq    %r13, %rdi                  /* flux pointer */

        /* ---------------------------------------------------------------- */
.Lface:
        /* ---- flattening factors: 4 evaluations ---- */
        leaq    -112(%rbp), %r11            /* cell f-2 */
        FLATJ   %r11, 0x040(%rsp)
        leaq    -56(%rbp), %r11             /* cell f-1 */
        FLATJ   %r11, 0x048(%rsp)
        leaq    0(%rbp), %r11               /* cell f */
        FLATJ   %r11, 0x050(%rsp)
        leaq    56(%rbp), %r11              /* cell f+1 */
        FLATJ   %r11, 0x058(%rsp)

        movsd   0x040(%rsp), %xmm0
        minsd   0x048(%rsp), %xmm0
        minsd   0x050(%rsp), %xmm0
        movsd   %xmm0, 0x060(%rsp)
        movsd   %xmm0, 0x068(%rsp)          /* fA (duplicated) */

        movsd   0x048(%rsp), %xmm1
        minsd   0x050(%rsp), %xmm1
        minsd   0x058(%rsp), %xmm1
        movsd   %xmm1, 0x070(%rsp)
        movsd   %xmm1, 0x078(%rsp)          /* fB (duplicated) */

        /* ---- reconstruction: cell A = f-1 -> Q+  ---- */
        leaq    -56(%rbp), %r11
        WENO2   %r11, 0x060(%rsp), 0x080(%rsp), 0x100(%rsp)
        leaq    -40(%rbp), %r11
        WENO2   %r11, 0x060(%rsp), 0x090(%rsp), 0x110(%rsp)
        leaq    -24(%rbp), %r11
        WENO2   %r11, 0x060(%rsp), 0x0A0(%rsp), 0x120(%rsp)
        leaq    -8(%rbp), %r11
        WENO2   %r11, 0x060(%rsp), 0x0B0(%rsp), 0x130(%rsp)

        /* ---- reconstruction: cell B = f -> Q- ---- */
        leaq    0(%rbp), %r11
        WENO2   %r11, 0x070(%rsp), 0x100(%rsp), 0x0C0(%rsp)
        leaq    16(%rbp), %r11
        WENO2   %r11, 0x070(%rsp), 0x110(%rsp), 0x0D0(%rsp)
        leaq    32(%rbp), %r11
        WENO2   %r11, 0x070(%rsp), 0x120(%rsp), 0x0E0(%rsp)
        leaq    48(%rbp), %r11
        WENO2   %r11, 0x070(%rsp), 0x130(%rsp), 0x0F0(%rsp)

        /* ---- face states with floors ---- */
        /* L = Q+_A at 0x080 ; R = Q-_B at 0x0C0 ; store clamped at 0x140/0x180 */
        movsd   0x080(%rsp), %xmm0
        maxsd   0x008(%rsp), %xmm0
        movsd   %xmm0, 0x140(%rsp)          /* rhoL */
        movsd   0x088(%rsp), %xmm1
        movsd   %xmm1, 0x148(%rsp)          /* uL */
        movsd   0x090(%rsp), %xmm1
        movsd   %xmm1, 0x150(%rsp)          /* vL */
        movsd   0x098(%rsp), %xmm1
        movsd   %xmm1, 0x158(%rsp)          /* wL */
        movsd   0x0A0(%rsp), %xmm1
        maxsd   0x010(%rsp), %xmm1
        movsd   %xmm1, 0x160(%rsp)          /* pL */
        movsd   0x0A8(%rsp), %xmm1
        movsd   %xmm1, 0x168(%rsp)          /* gammaL */
        movsd   0x0B0(%rsp), %xmm1
        movsd   %xmm1, 0x170(%rsp)          /* epsL */

        movsd   0x0C0(%rsp), %xmm0
        maxsd   0x008(%rsp), %xmm0
        movsd   %xmm0, 0x180(%rsp)          /* rhoR */
        movsd   0x0C8(%rsp), %xmm1
        movsd   %xmm1, 0x188(%rsp)          /* uR */
        movsd   0x0D0(%rsp), %xmm1
        movsd   %xmm1, 0x190(%rsp)          /* vR */
        movsd   0x0D8(%rsp), %xmm1
        movsd   %xmm1, 0x198(%rsp)          /* wR */
        movsd   0x0E0(%rsp), %xmm1
        maxsd   0x010(%rsp), %xmm1
        movsd   %xmm1, 0x1A0(%rsp)          /* pR */
        movsd   0x0E8(%rsp), %xmm1
        movsd   %xmm1, 0x1A8(%rsp)          /* gammaR */
        movsd   0x0F0(%rsp), %xmm1
        movsd   %xmm1, 0x1B0(%rsp)          /* epsR */

        /* ---- H = (shock[A]!=0) || (shock[B]!=0)  ---- */
        movq    (%rsi), %rax                /* shock[f] = shock[A] */
        movq    8(%rsi), %rdx               /* shock[f+1] = shock[B] */
        orq     %rdx, %rax                  /* !=0 if either */
        movq    %rax, 0x038(%rsp)           /* Hflag */

        /* ---- validity check on the two states ---- */
        movsd   0x000(%rsp), %xmm8          /* tau = tiny */
        movsd   0x140(%rsp), %xmm0
        xorpd   %xmm7, %xmm7
        ucomisd %xmm7, %xmm0
        jbe     .Lbad
        ucomisd %xmm8, %xmm0
        jb      .Lbad
        movsd   0x160(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     .Lbad
        ucomisd %xmm8, %xmm0
        jb      .Lbad
        movsd   0x180(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     .Lbad
        ucomisd %xmm8, %xmm0
        jb      .Lbad
        movsd   0x1A0(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jbe     .Lbad
        ucomisd %xmm8, %xmm0
        jb      .Lbad
        jmp     .Lgood

.Lbad:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 0x2A0(%rsp)
        movupd  %xmm0, 0x2B0(%rsp)
        movsd   %xmm0, 0x2C0(%rsp)
        jmp     .Lvisc

        /* ---------------------------------------------------------------- */
.Lgood:
        /* c_s = sqrt(gamma_s p_s / rho_s) */
        movsd   0x168(%rsp), %xmm0
        mulsd   0x160(%rsp), %xmm0
        divsd   0x140(%rsp), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, 0x360(%rsp)          /* cL */
        movsd   0x1A8(%rsp), %xmm1
        mulsd   0x1A0(%rsp), %xmm1
        divsd   0x180(%rsp), %xmm1
        sqrtsd  %xmm1, %xmm1
        movsd   %xmm1, 0x368(%rsp)          /* cR */

        /* S_L, S_R */
        movsd   0x148(%rsp), %xmm2          /* uL */
        movsd   0x188(%rsp), %xmm3          /* uR */
        movsd   %xmm2, %xmm4
        subsd   %xmm0, %xmm4
        movsd   %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        minsd   %xmm5, %xmm4
        movsd   %xmm4, 0x338(%rsp)          /* S_L */
        movsd   %xmm2, %xmm6
        addsd   %xmm0, %xmm6
        movsd   %xmm3, %xmm7
        addsd   %xmm1, %xmm7
        maxsd   %xmm7, %xmm6
        movsd   %xmm6, 0x340(%rsp)          /* S_R */

        /* E_s = 0.5 rho |u|^2 + eps_s   -> 0x178 (EL), 0x1B8 (ER) */
        movsd   0x140(%rsp), %xmm0
        movsd   0x148(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   0x150(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   0x158(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   .LC_half(%rip), %xmm1
        addsd   0x170(%rsp), %xmm1
        movsd   %xmm1, 0x178(%rsp)          /* EL */

        movsd   0x180(%rsp), %xmm0
        movsd   0x188(%rsp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   0x190(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   0x198(%rsp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   .LC_half(%rip), %xmm1
        addsd   0x1B0(%rsp), %xmm1
        movsd   %xmm1, 0x1B8(%rsp)          /* ER */

        /* rho_s u_s */
        movsd   0x148(%rsp), %xmm0
        mulsd   0x140(%rsp), %xmm0
        movsd   %xmm0, 0x328(%rsp)          /* rhouL */
        movsd   0x188(%rsp), %xmm1
        mulsd   0x180(%rsp), %xmm1
        movsd   %xmm1, 0x330(%rsp)          /* rhouR */

        /* U_L (0x180 region shifted: see layout) */
        movsd   0x140(%rsp), %xmm2
        movsd   %xmm2, 0x1C0(%rsp)          /* U_L[0] */
        movsd   %xmm0, 0x1C8(%rsp)          /* U_L[1] */
        movsd   0x150(%rsp), %xmm2
        mulsd   0x140(%rsp), %xmm2
        movsd   %xmm2, 0x1D0(%rsp)
        movsd   0x158(%rsp), %xmm2
        mulsd   0x140(%rsp), %xmm2
        movsd   %xmm2, 0x1D8(%rsp)
        movsd   0x178(%rsp), %xmm2
        movsd   %xmm2, 0x1E0(%rsp)          /* U_L[4] */

        /* U_R */
        movsd   0x180(%rsp), %xmm2
        movsd   %xmm2, 0x1F0(%rsp)
        movsd   %xmm1, 0x1F8(%rsp)
        movsd   0x190(%rsp), %xmm2
        mulsd   0x180(%rsp), %xmm2
        movsd   %xmm2, 0x200(%rsp)
        movsd   0x198(%rsp), %xmm2
        mulsd   0x180(%rsp), %xmm2
        movsd   %xmm2, 0x208(%rsp)
        movsd   0x1B8(%rsp), %xmm2
        movsd   %xmm2, 0x210(%rsp)          /* U_R[4] */

        /* F_L */
        movsd   %xmm0, 0x220(%rsp)          /* rhouL */
        movsd   0x148(%rsp), %xmm3          /* uL */
        movsd   %xmm0, %xmm4
        mulsd   %xmm3, %xmm4                /* rhouL*uL */
        addsd   0x160(%rsp), %xmm4          /* + pL */
        movsd   %xmm4, 0x228(%rsp)
        movsd   0x150(%rsp), %xmm4          /* vL */
        mulsd   %xmm0, %xmm4                /* rhouL*vL */
        movsd   %xmm4, 0x230(%rsp)
        movsd   0x158(%rsp), %xmm4          /* wL */
        mulsd   %xmm0, %xmm4
        movsd   %xmm4, 0x238(%rsp)
        movsd   0x178(%rsp), %xmm4          /* EL */
        addsd   0x160(%rsp), %xmm4          /* EL+pL */
        mulsd   %xmm3, %xmm4                /* *(uL) */
        movsd   %xmm4, 0x240(%rsp)          /* F_L[4] */

        /* F_R */
        movsd   %xmm1, 0x250(%rsp)          /* rhouR */
        movsd   0x188(%rsp), %xmm3          /* uR */
        movsd   %xmm1, %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x1A0(%rsp), %xmm4
        movsd   %xmm4, 0x258(%rsp)
        movsd   0x190(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 0x260(%rsp)
        movsd   0x198(%rsp), %xmm4
        mulsd   %xmm1, %xmm4
        movsd   %xmm4, 0x268(%rsp)
        movsd   0x1B8(%rsp), %xmm4
        addsd   0x1A0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm4, 0x270(%rsp)          /* F_R[4] */

        /* q* */
        movsd   0x340(%rsp), %xmm2          /* S_R */
        movsd   %xmm2, %xmm4
        subsd   0x188(%rsp), %xmm4          /* S_R - uR = N_R */
        movsd   %xmm4, 0x348(%rsp)          /* N_R */
        movsd   0x338(%rsp), %xmm3          /* S_L */
        movsd   %xmm3, %xmm5
        subsd   0x148(%rsp), %xmm5          /* N_L */
        movsd   %xmm5, 0x350(%rsp)          /* N_L */

        /* numerator = rhouR*N_R - rhouL*N_L + pL - pR */
        movsd   0x330(%rsp), %xmm6
        mulsd   %xmm4, %xmm6
        movsd   0x328(%rsp), %xmm7
        mulsd   %xmm5, %xmm7
        subsd   %xmm7, %xmm6
        addsd   0x160(%rsp), %xmm6
        subsd   0x1A0(%rsp), %xmm6
        /* denominator = rhoR*N_R - rhoL*N_L */
        movsd   0x180(%rsp), %xmm7
        mulsd   %xmm4, %xmm7
        movsd   0x140(%rsp), %xmm8
        mulsd   %xmm5, %xmm8
        subsd   %xmm8, %xmm7
        divsd   %xmm7, %xmm6
        movsd   %xmm6, 0x320(%rsp)          /* q* */

        /* p* = rhoL*N_L*(q* - uL) + pL */
        movsd   %xmm6, %xmm7
        subsd   0x148(%rsp), %xmm7
        movsd   0x140(%rsp), %xmm8
        mulsd   0x350(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   0x160(%rsp), %xmm8
        movsd   %xmm8, 0x318(%rsp)          /* p* */

        /* D_L = S_L - q*, D_R = S_R - q* */
        movsd   0x338(%rsp), %xmm0
        subsd   %xmm6, %xmm0
        movsd   %xmm0, 0x358(%rsp)          /* D_L */
        movsd   0x340(%rsp), %xmm0
        subsd   %xmm6, %xmm0
        movsd   %xmm0, 0x310(%rsp)          /* D_R */

        /* ---- flux selection ---- */
        /* branch 1 : S_L >= 0 -> F_L  */
        xorpd   %xmm7, %xmm7
        movsd   0x338(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        ja      .Lcpyleft                    /* S_L > 0 */
        ucomisd %xmm7, %xmm0
        je      .Lcpyleft                    /* S_L == 0 */
        /* hybrid? */
        movq    0x020(%rsp), %rax
        testq   %rax, %rax
        jz      .Lnonhy
        movq    0x038(%rsp), %rax
        testq   %rax, %rax
        jnz     .Lhybrid

.Lnonhy:
        /* S_L < 0 */
        movsd   0x320(%rsp), %xmm0
        ucomisd %xmm7, %xmm0
        jb      .Lstar_right                 /* q* < 0 */
        /* q* >= 0 : F_L + S_L (U*_L - U_L) */
        /* U*_L */
        movsd   0x140(%rsp), %xmm1           /* rhoL */
        mulsd   0x350(%rsp), %xmm1           /* rhoL N_L */
        divsd   0x358(%rsp), %xmm1           /* rho*_L */
        movsd   %xmm1, 0x280(%rsp)
        mulsd   0x320(%rsp), %xmm1           /* rho*_L q* */
        movsd   %xmm1, 0x288(%rsp)
        movsd   0x1D0(%rsp), %xmm1           /* rhoL vL */
        mulsd   0x350(%rsp), %xmm1
        divsd   0x358(%rsp), %xmm1
        movsd   %xmm1, 0x290(%rsp)
        movsd   0x1D8(%rsp), %xmm1           /* rhoL wL */
        mulsd   0x350(%rsp), %xmm1
        divsd   0x358(%rsp), %xmm1
        movsd   %xmm1, 0x298(%rsp)
        movsd   0x178(%rsp), %xmm1           /* EL */
        mulsd   0x350(%rsp), %xmm1
        movsd   0x318(%rsp), %xmm2           /* p* */
        mulsd   0x320(%rsp), %xmm2           /* p* q* */
        addsd   %xmm2, %xmm1
        movsd   0x160(%rsp), %xmm2           /* pL */
        mulsd   0x148(%rsp), %xmm2           /* pL uL */
        subsd   %xmm2, %xmm1
        divsd   0x358(%rsp), %xmm1
        movsd   %xmm1, 0x2A0(%rsp)

        /* F = F_L + S_L (U*_L - U_L) */
        movsd   0x338(%rsp), %xmm3           /* S_L */
        movsd   0x280(%rsp), %xmm4
        subsd   0x1C0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x220(%rsp), %xmm4
        movsd   %xmm4, 0x2C0(%rsp)
        movsd   0x288(%rsp), %xmm4
        subsd   0x1C8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x228(%rsp), %xmm4
        movsd   %xmm4, 0x2C8(%rsp)
        movsd   0x290(%rsp), %xmm4
        subsd   0x1D0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x230(%rsp), %xmm4
        movsd   %xmm4, 0x2D0(%rsp)
        movsd   0x298(%rsp), %xmm4
        subsd   0x1D8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x238(%rsp), %xmm4
        movsd   %xmm4, 0x2D8(%rsp)
        movsd   0x2A0(%rsp), %xmm4
        subsd   0x1E0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x240(%rsp), %xmm4
        movsd   %xmm4, 0x2E0(%rsp)
        jmp     .Lvisc

.Lstar_right:
        /* q* < 0 */
        movsd   0x340(%rsp), %xmm0          /* S_R */
        ucomisd %xmm7, %xmm0
        jb      .Lfr                        /* S_R < 0 -> F_R */
        /* q* < 0 && S_R >= 0 : F_R + S_R (U*_R - U_R) */
        movsd   0x180(%rsp), %xmm1
        mulsd   0x348(%rsp), %xmm1
        divsd   0x310(%rsp), %xmm1
        movsd   %xmm1, 0x2A8(%rsp)
        mulsd   0x320(%rsp), %xmm1
        movsd   %xmm1, 0x2B0(%rsp)
        movsd   0x200(%rsp), %xmm1
        mulsd   0x348(%rsp), %xmm1
        divsd   0x310(%rsp), %xmm1
        movsd   %xmm1, 0x2B8(%rsp)
        movsd   0x208(%rsp), %xmm1
        mulsd   0x348(%rsp), %xmm1
        divsd   0x310(%rsp), %xmm1
        movsd   %xmm1, 0x2E8(%rsp)
        movsd   0x1B8(%rsp), %xmm1
        mulsd   0x348(%rsp), %xmm1
        movsd   0x318(%rsp), %xmm2
        mulsd   0x320(%rsp), %xmm2
        addsd   %xmm2, %xmm1
        movsd   0x1A0(%rsp), %xmm2
        mulsd   0x188(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   0x310(%rsp), %xmm1
        movsd   %xmm1, 0x2F0(%rsp)

        movsd   0x340(%rsp), %xmm3          /* S_R */
        movsd   0x2A8(%rsp), %xmm4
        subsd   0x1F0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x250(%rsp), %xmm4
        movsd   %xmm4, 0x2C0(%rsp)
        movsd   0x2B0(%rsp), %xmm4
        subsd   0x1F8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x258(%rsp), %xmm4
        movsd   %xmm4, 0x2C8(%rsp)
        movsd   0x2B8(%rsp), %xmm4
        subsd   0x200(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x260(%rsp), %xmm4
        movsd   %xmm4, 0x2D0(%rsp)
        movsd   0x2E8(%rsp), %xmm4
        subsd   0x208(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x268(%rsp), %xmm4
        movsd   %xmm4, 0x2D8(%rsp)
        movsd   0x2F0(%rsp), %xmm4
        subsd   0x270(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   0x2C0(%rsp), %xmm4          /* note: F_R[4] at 0x2C0? */
        movsd   %xmm4, 0x2E0(%rsp)
        jmp     .Lvisc

.Lfr:
        /* F = F_R */
        movsd   0x250(%rsp), %xmm0
        movsd   %xmm0, 0x2C0(%rsp)
        movsd   0x258(%rsp), %xmm0
        movsd   %xmm0, 0x2C8(%rsp)
        movsd   0x260(%rsp), %xmm0
        movsd   %xmm0, 0x2D0(%rsp)
        movsd   0x268(%rsp), %xmm0
        movsd   %xmm0, 0x2D8(%rsp)
        movsd   0x270(%rsp), %xmm0
        movsd   %xmm0, 0x2E0(%rsp)
        jmp     .Lvisc

.Lcpyleft:
        /* F = F_L */
        movsd   0x220(%rsp), %xmm0
        movsd   %xmm0, 0x2C0(%rsp)
        movsd   0x228(%rsp), %xmm0
        movsd   %xmm0, 0x2C8(%rsp)
        movsd   0x230(%rsp), %xmm0
        movsd   %xmm0, 0x2D0(%rsp)
        movsd   0x238(%rsp), %xmm0
        movsd   %xmm0, 0x2D8(%rsp)
        movsd   0x240(%rsp), %xmm0
        movsd   %xmm0, 0x2E0(%rsp)
        jmp     .Lvisc

.Lhybrid:
        xorpd   %xmm7, %xmm7
        movsd   0x338(%rsp), %xmm0          /* S_L */
        ucomisd %xmm7, %xmm0
        jbe     .Lhy2
        /* S_L > 0 -> F_L */
        movsd   0x220(%rsp), %xmm0
        movsd   %xmm0, 0x2C0(%rsp)
        movsd   0x228(%rsp), %xmm0
        movsd   %xmm0, 0x2C8(%rsp)
        movsd   0x230(%rsp), %xmm0
        movsd   %xmm0, 0x2D0(%rsp)
        movsd   0x238(%rsp), %xmm0
        movsd   %xmm0, 0x2D8(%rsp)
        movsd   0x240(%rsp), %xmm0
        movsd   %xmm0, 0x2E0(%rsp)
        jmp     .Lvisc

.Lhy2:
        /* S_L <= 0 */
        movsd   0x340(%rsp), %xmm1          /* S_R */
        ucomisd %xmm7, %xmm1
        jb      .Lhy3
        /* S_R >= 0, S_L <= 0 -> (S_R F_L - S_L F_R + S_R S_L (U_R-U_L))/(S_R-S_L) */
        movsd   %xmm1, %xmm2
        subsd   %xmm0, %xmm2                /* S_R - S_L */
        /* r = S_R*S_L */
        movsd   %xmm1, %xmm3
        mulsd   %xmm0, %xmm3
        /* U_R - U_L */
        movsd   0x1F0(%rsp), %xmm4
        subsd   0x1C0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4                /* r*(UR-UL)[0] */
        movsd   %xmm1, %xmm5
        mulsd   0x220(%rsp), %xmm5          /* S_R F_L[0] */
        movsd   %xmm0, %xmm6
        mulsd   0x250(%rsp), %xmm6          /* S_L F_R[0] */
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 0x2C0(%rsp)

        movsd   0x1F8(%rsp), %xmm4
        subsd   0x1C8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm1, %xmm5
        mulsd   0x228(%rsp), %xmm5
        movsd   %xmm0, %xmm6
        mulsd   0x258(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 0x2C8(%rsp)

        movsd   0x200(%rsp), %xmm4
        subsd   0x1D0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm1, %xmm5
        mulsd   0x230(%rsp), %xmm5
        movsd   %xmm0, %xmm6
        mulsd   0x260(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 0x2D0(%rsp)

        movsd   0x208(%rsp), %xmm4
        subsd   0x1D8(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm1, %xmm5
        mulsd   0x238(%rsp), %xmm5
        movsd   %xmm0, %xmm6
        mulsd   0x268(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 0x2D8(%rsp)

        movsd   0x210(%rsp), %xmm4
        subsd   0x1E0(%rsp), %xmm4
        mulsd   %xmm3, %xmm4
        movsd   %xmm1, %xmm5
        mulsd   0x240(%rsp), %xmm5
        movsd   %xmm0, %xmm6
        mulsd   0x270(%rsp), %xmm6
        subsd   %xmm6, %xmm5
        addsd   %xmm4, %xmm5
        divsd   %xmm2, %xmm5
        movsd   %xmm5, 0x2E0(%rsp)
        jmp     .Lvisc

.Lhy3:
        /* S_R < 0 -> F_R */
        movsd   0x250(%rsp), %xmm0
        movsd   %xmm0, 0x2C0(%rsp)
        movsd   0x258(%rsp), %xmm0
        movsd   %xmm0, 0x2C8(%rsp)
        movsd   0x260(%rsp), %xmm0
        movsd   %xmm0, 0x2D0(%rsp)
        movsd   0x268(%rsp), %xmm0
        movsd   %xmm0, 0x2D8(%rsp)
        movsd   0x270(%rsp), %xmm0
        movsd   %xmm0, 0x2E0(%rsp)

        /* ---------------- viscosity ---------------- */
.Lvisc:
        /* nu = cvisc*max(u_A - u_B, 0) */
        movsd   -48(%rbp), %xmm0            /* u_A */
        subsd   8(%rbp), %xmm0              /* u_A - u_B */
        xorpd   %xmm7, %xmm7
        maxsd   %xmm7, %xmm0
        mulsd   0x018(%rsp), %xmm0          /* nu */

        /* W_A from cell A at -56(%rbp), W_B from cell B at 0(%rbp) */
        /* W_C[0..3] = (rho, rho u, rho v, rho w) */
        movsd   -56(%rbp), %xmm1            /* rhoA */
        movsd   %xmm1, 0x2F8(%rsp)          /* W_A[0] */
        movsd   -48(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x300(%rsp)
        movsd   -40(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x308(%rsp)
        movsd   -32(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x310(%rsp)
        /* E^v_A */
        movsd   -48(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   -40(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   -32(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   .LC_half(%rip), %xmm2
        addsd   -8(%rbp), %xmm2
        movsd   %xmm2, 0x318(%rsp)          /* W_A[4] */

        movsd   0(%rbp), %xmm1
        movsd   %xmm1, 0x320(%rsp)
        movsd   8(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x328(%rsp)
        movsd   16(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x330(%rsp)
        movsd   24(%rbp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   %xmm2, 0x338(%rsp)
        movsd   8(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   .LC_half(%rip), %xmm2
        addsd   48(%rbp), %xmm2
        movsd   %xmm2, 0x340(%rsp)          /* W_B[4] */

        /* flux = F^R + nu (W_A - W_B) */
        movsd   0x2C0(%rsp), %xmm1
        movsd   0x2F8(%rsp), %xmm2
        subsd   0x320(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 0x348(%rsp)

        movsd   0x2C8(%rsp), %xmm1
        movsd   0x300(%rsp), %xmm2
        subsd   0x328(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 0x350(%rsp)

        movsd   0x2D0(%rsp), %xmm1
        movsd   0x308(%rsp), %xmm2
        subsd   0x330(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 0x358(%rsp)

        movsd   0x2D8(%rsp), %xmm1
        movsd   0x310(%rsp), %xmm2
        subsd   0x338(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 0x360(%rsp)

        movsd   0x2E0(%rsp), %xmm1
        movsd   0x318(%rsp), %xmm2
        subsd   0x340(%rsp), %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, %xmm1
        movsd   %xmm1, 0x368(%rsp)

        /* store to flux[5f] */
        movsd   0x348(%rsp), %xmm0
        movsd   %xmm0, 0(%rdi)
        movsd   0x350(%rsp), %xmm0
        movsd   %xmm0, 8(%rdi)
        movsd   0x358(%rsp), %xmm0
        movsd   %xmm0, 16(%rdi)
        movsd   0x360(%rsp), %xmm0
        movsd   %xmm0, 24(%rdi)
        movsd   0x368(%rsp), %xmm0
        movsd   %xmm0, 32(%rdi)

        /* advance */
        addq    $40, %rdi
        addq    $8, %rsi
        addq    $56, %rbp
        addq    $1, %rbx
        cmpq    %r14, %rbx
        jbe     .Lface

        addq    $0x3C8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spark_faceflux, .-spark_faceflux
