.section .rodata
.align 16
C_1_0:        .double 1.0
C_0_0:        .double 0.0
C_0_85:       .double 0.85
C_0_75:       .double 0.75
C_0_25:       .double 0.25
C_1e_99:      .double 1e-99
C_0_1:        .double 0.1
C_0_6:        .double 0.6
C_0_3:        .double 0.3
C_13_12:      .double 13.0/12.0
C_1e_36:      .double 1e-36
C_2_6:        .double 2.0/6.0
C_m7_6:       .double -7.0/6.0
C_11_6:       .double 11.0/6.0
C_m1_6:       .double -1.0/6.0
C_5_6:        .double 5.0/6.0
C_0_5:        .double 0.5
C_2_0:        .double 2.0
C_4_0:        .double 4.0
C_3_0:        .double 3.0
C_m1_0:       .double -1.0
C_10_0:       .double 10.0
C_6_0:        .double 6.0
C_ABS_MASK:   .quad 0x7FFFFFFFFFFFFFFF

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $768, %rsp

    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* q */
    movq    %rdx, %r14        /* shock */
    movq    %rcx, %rbx        /* hybrid */
    movq    56(%rbp), %r15    /* flux (8 args pushed before call, 6 regs saved = 48, flux at rbp+56) */
    movsd   %xmm0, -8(%rbp)   /* tiny */
    movsd   %xmm1, -16(%rbp)  /* smalldens */
    movsd   %xmm2, -24(%rbp)  /* smallpres */
    movsd   %xmm3, -32(%rbp)  /* cvisc */

    pxor    %xmm0, %xmm0
    movupd  %xmm0, -300(%rbp) /* prevp[0..1] */
    movupd  %xmm0, -292(%rbp) /* prevp[2..3] */
    movupd  %xmm0, -284(%rbp) /* prevp[4..5] */
    movsd   %xmm0, -276(%rbp) /* prevp[6] */

    movq    $-1, %r10         /* c = -1 */

.Lmain_loop:
    cmpq    %r12, %r10
    jg      .Lmain_end

    /* --- flattening(q, c) --- */
    movsd   C_1_0(%rip), %xmm14   /* m = 1.0 */
    movq    %r10, %r11            /* ii = c */
    subq    $1, %r11              /* ii = c-1 */
    movq    $3, %rax              /* loop 3 times */
.Lflatten_loop:
    leaq    4(%r11), %rcx         /* ii+4 */
    imulq   $56, %rcx
    addq    %r13, %rcx            /* rcx = &q[7*(ii+4)] */

    /* dp = Q(ii+1, PRES) - Q(ii-1, PRES) */
    movsd   88(%rcx), %xmm0
    movsd   -24(%rcx), %xmm1
    subsd   %xmm1, %xmm0          /* dp */

    /* dp2 = Q(ii+2, PRES) - Q(ii-2, PRES) */
    movsd   144(%rcx), %xmm2
    movsd   -80(%rcx), %xmm3
    subsd   %xmm3, %xmm2          /* dp2 */

    movapd  %xmm0, %xmm1
    andpd   C_ABS_MASK(%rip), %xmm1   /* ad = |dp| */
    movapd  %xmm2, %xmm3
    andpd   C_ABS_MASK(%rip), %xmm3   /* ad2 = |dp2| */

    maxsd   C_1e_99(%rip), %xmm3
    divsd   %xmm3, %xmm1              /* beta = ad / max(ad2, 1e-99) */

    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    movsd   40(%rcx), %xmm4           /* gamc */
    movsd   32(%rcx), %xmm5           /* pres */
    mulsd   %xmm5, %xmm4
    movapd  %xmm0, %xmm3
    andpd   C_ABS_MASK(%rip), %xmm3
    divsd   %xmm4, %xmm3              /* z */

    /* f = (0.85 - beta) / 0.1 */
    movsd   C_0_85(%rip), %xmm4
    subsd   %xmm1, %xmm4
    divsd   C_0_1(%rip), %xmm4
    maxsd   C_0_0(%rip), %xmm4
    minsd   C_1_0(%rip), %xmm4

    /* if (Q(ii+1, VELX) < Q(ii-1, VELX)) */
    movsd   64(%rcx), %xmm5
    movsd   -48(%rcx), %xmm6
    ucomisd %xmm6, %xmm5
    jae     .Lflatten_no_fz

    movsd   C_0_75(%rip), %xmm5
    subsd   %xmm3, %xmm5
    divsd   C_0_5(%rip), %xmm5
    maxsd   C_0_0(%rip), %xmm5
    minsd   C_1_0(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    jmp     .Lflatten_f_done

.Lflatten_no_fz:
    movsd   C_1_0(%rip), %xmm4

.Lflatten_f_done:
    minsd   %xmm4, %xmm14           /* m = min(m, f) */
    incq    %r11
    decq    %rax
    jnz     .Lflatten_loop

    movsd   %xmm14, -40(%rbp)       /* store f */

    /* --- reconstruct(q, c, f, smalldens, smallpres, qm, qp) --- */
    xorl    %eax, %eax              /* v = 0 */
.Lrecon_v_loop:
    cmpl    $7, %eax
    jge     .Lrecon_v_done

    leaq    4(%r10), %rcx           /* c+4 */
    imulq   $56, %rcx
    addq    %r13, %rcx              /* rcx = &q[7*(c+4)] */
    movl    %eax, %edx
    shlq    $3, %rdx                /* v*8 */

    /* Load s0..s4 */
    movsd   -112(%rcx, %rdx), %xmm0 /* s0 */
    movsd   -56(%rcx, %rdx), %xmm1  /* s1 */
    movsd   (%rcx, %rdx), %xmm2     /* s2 */
    movsd   56(%rcx, %rdx), %xmm3   /* s3 */
    movsd   112(%rcx, %rdx), %xmm4  /* s4 */

    /* b1 */
    movapd  %xmm0, %xmm5
    mulsd   C_2_0(%rip), %xmm1
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5            /* t */
    movapd  %xmm0, %xmm6
    mulsd   C_4_0(%rip), %xmm1
    subsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   C_3_0(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* u */
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   C_13_12(%rip), %xmm7
    movapd  %xmm6, %xmm8
    mulsd   C_0_25(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* b1 in xmm7 */

    /* b2 */
    movapd  %xmm1, %xmm5
    mulsd   C_2_0(%rip), %xmm2
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5            /* t */
    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6            /* u */
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movapd  %xmm5, %xmm8
    mulsd   C_13_12(%rip), %xmm8
    movapd  %xmm6, %xmm9
    mulsd   C_0_25(%rip), %xmm9
    addsd   %xmm9, %xmm8            /* b2 in xmm8 */

    /* b3 */
    movapd  %xmm2, %xmm5
    mulsd   C_2_0(%rip), %xmm3
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5            /* t */
    movapd  %xmm2, %xmm6
    mulsd   C_3_0(%rip), %xmm6
    movapd  %xmm3, %xmm9
    mulsd   C_4_0(%rip), %xmm9
    subsd   %xmm9, %xmm6
    addsd   %xmm4, %xmm6            /* u */
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    movapd  %xmm5, %xmm9
    mulsd   C_13_12(%rip), %xmm9
    movapd  %xmm6, %xmm10
    mulsd   C_0_25(%rip), %xmm10
    addsd   %xmm10, %xmm9           /* b3 in xmm9 */

    /* tau = |b1 - b3| */
    movapd  %xmm7, %xmm5
    subsd   %xmm9, %xmm5
    andpd   C_ABS_MASK(%rip), %xmm5 /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd   C_1e_36(%rip), %xmm6
    addsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm5
    addsd   C_1_0(%rip), %xmm5
    movapd  %xmm5, %xmm7            /* b1 */

    movapd  %xmm5, %xmm6            /* tau */
    addsd   C_1e_36(%rip), %xmm8
    divsd   %xmm8, %xmm6
    addsd   C_1_0(%rip), %xmm6
    movapd  %xmm6, %xmm8            /* b2 */

    movapd  %xmm5, %xmm6            /* tau */
    addsd   C_1e_36(%rip), %xmm9
    divsd   %xmm9, %xmm6
    addsd   C_1_0(%rip), %xmm6
    movapd  %xmm6, %xmm9            /* b3 */

    /* up weights: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 */
    movapd  %xmm7, %xmm5
    mulsd   C_0_1(%rip), %xmm5      /* a1 */
    movapd  %xmm8, %xmm6
    mulsd   C_0_6(%rip), %xmm6      /* a2 */
    movapd  %xmm9, %xmm10
    mulsd   C_0_3(%rip), %xmm10     /* a3 */

    /* Save a1,a2,a3,inv to stack (-48..-72) */
    movsd   %xmm5, -48(%rbp)
    movsd   %xmm6, -56(%rbp)
    movsd   %xmm10, -64(%rbp)
    movapd  %xmm5, %xmm11
    addsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm11
    movsd   C_1_0(%rip), %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, -72(%rbp)       /* inv */

    /* up = inv * (a1*(2/6 s0 -7/6 s1 +11/6 s2) + a2*(-1/6 s1 +5/6 s2 +2/6 s3) + a3*(2/6 s2 +5/6 s3 -1/6 s4)) */
    movsd   -48(%rbp), %xmm5
    movsd   -56(%rbp), %xmm6
    movsd   -64(%rbp), %xmm10
    movsd   -72(%rbp), %xmm11       /* inv */

    /* t1 */
    movapd  %xmm0, %xmm12
    mulsd   C_2_6(%rip), %xmm12
    movapd  %xmm1, %xmm13
    mulsd   C_m7_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm2, %xmm13
    mulsd   C_11_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm5, %xmm12

    /* t2 */
    movapd  %xmm1, %xmm13
    mulsd   C_m1_6(%rip), %xmm13
    movapd  %xmm2, %xmm14
    mulsd   C_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm3, %xmm14
    mulsd   C_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm6, %xmm13

    /* t3 */
    movapd  %xmm2, %xmm14
    mulsd   C_2_6(%rip), %xmm14
    movapd  %xmm3, %xmm15
    mulsd   C_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    mulsd   C_m1_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14

    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12
    mulsd   %xmm11, %xmm12          /* up in xmm12 */

    /* up = f * up + (1-f) * s2 */
    movsd   -40(%rbp), %xmm13       /* f */
    movapd  %xmm12, %xmm14
    mulsd   %xmm13, %xmm14
    movsd   C_1_0(%rip), %xmm15
    subsd   %xmm13, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14          /* up final in xmm14 */

    /* um weights: a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd   -48(%rbp), %xmm5        /* 0.1*b1 */
    mulsd   C_3_0(%rip), %xmm5      /* 0.3*b1 */
    movsd   -56(%rbp), %xmm6        /* 0.6*b2 */
    movsd   -64(%rbp), %xmm10       /* 0.3*b3 */
    divsd   C_3_0(%rip), %xmm10     /* 0.1*b3 */

    movapd  %xmm5, %xmm11
    addsd   %xmm6, %xmm11
    addsd   %xmm10, %xmm11
    movsd   C_1_0(%rip), %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, -72(%rbp)       /* inv */

    /* um = inv * (a1*(-1/6 s0 +5/6 s1 +2/6 s2) + a2*(2/6 s1 +5/6 s2 -1/6 s3) + a3*(11/6 s2 -7/6 s3 +2/6 s4)) */
    /* t1 */
    movapd  %xmm0, %xmm11
    mulsd   C_m1_6(%rip), %xmm11
    movapd  %xmm1, %xmm12
    mulsd   C_5_6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm2, %xmm12
    mulsd   C_2_6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm5, %xmm11

    /* t2 */
    movapd  %xmm1, %xmm12
    mulsd   C_2_6(%rip), %xmm12
    movapd  %xmm2, %xmm13
    mulsd   C_5_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm3, %xmm13
    mulsd   C_m1_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm6, %xmm12

    /* t3 */
    movapd  %xmm2, %xmm13
    mulsd   C_11_6(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   C_m7_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm4, %xmm14
    mulsd   C_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm10, %xmm13

    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    mulsd   -72(%rbp), %xmm11       /* um in xmm11 */

    /* um = f * um + (1-f) * s2 */
    movsd   -40(%rbp), %xmm12       /* f */
    movapd  %xmm11, %xmm13
    mulsd   %xmm12, %xmm13
    movsd   C_1_0(%rip), %xmm14
    subsd   %xmm12, %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13          /* um final in xmm13 */

    /* if ((up - s2) * (s2 - um) <= 0) up=s2, um=s2 */
    movapd  %xmm14, %xmm12          /* up */
    subsd   %xmm2, %xmm12
    movapd  %xmm2, %xmm11
    subsd   %xmm13, %xmm11
    mulsd   %xmm11, %xmm12
    ucomisd C_0_0(%rip), %xmm12
    ja      .Lrecon_no_clip
    movapd  %xmm2, %xmm14
    movapd  %xmm2, %xmm13

.Lrecon_no_clip:
    /* Store qp[v], qm[v] */
    /* qp at -412(%rbp), qm at -356(%rbp) */
    movl    %eax, %edx
    shlq    $3, %rdx
    movsd   %xmm14, -412(%rbp, %rdx) /* qp */
    movsd   %xmm13, -356(%rbp, %rdx) /* qm */

    incl    %eax
    jmp     .Lrecon_v_loop

.Lrecon_v_done:
    /* Clamp densities and pressures */
    /* qp[DENS] at -412, qp[PRES] at -412+32=-380 */
    /* qm[DENS] at -356, qm[PRES] at -356+32=-324 */
    movsd   -16(%rbp), %xmm0        /* smalldens */
    movsd   -412(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_dens_ok
    movsd   %xmm0, -412(%rbp)
.Lqp_dens_ok:
    movsd   -24(%rbp), %xmm0        /* smallpres */
    movsd   -380(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_pres_ok
    movsd   %xmm0, -380(%rbp)
.Lqp_pres_ok:
    movsd   -16(%rbp), %xmm0
    movsd   -356(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_dens_ok
    movsd   %xmm0, -356(%rbp)
.Lqm_dens_ok:
    movsd   -24(%rbp), %xmm0
    movsd   -324(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_pres_ok
    movsd   %xmm0, -324(%rbp)
.Lqm_pres_ok:

    /* --- if (c >= 0) Riemann + Viscosity --- */
    testq   %r10, %r10
    jl      .Lskip_riemann

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    %rbx, %rax
    testq   %rax, %rax
    jz      .Lhll_false
    movq    %r10, %rcx
    movq    (%r14, %rcx, 8), %rdx
    movq    8(%r14, %rcx, 8), %rsi
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    jz      .Lhll_false
    movq    $1, %rax
    jmp     .Lhll_done
.Lhll_false:
    xorl    %eax, %eax
.Lhll_done:
    movq    %rax, -48(%rbp)         /* hll flag */

    /* riemann(prevp, qm, hll, tiny, F) */
    /* Load L = prevp (-300), R = qm (-356) */
    movsd   -300(%rbp), %xmm0       /* rL */
    movsd   -292(%rbp), %xmm1       /* uL */
    movsd   -284(%rbp), %xmm2       /* velyL */
    movsd   -276(%rbp), %xmm3       /* velzL */
    movsd   -268(%rbp), %xmm4       /* pL */
    movsd   -260(%rbp), %xmm5       /* gamcL */
    movsd   -252(%rbp), %xmm6       /* rhoeL */

    movsd   -356(%rbp), %xmm7       /* rR */
    movsd   -348(%rbp), %xmm8       /* uR */
    movsd   -340(%rbp), %xmm9       /* velyR */
    movsd   -332(%rbp), %xmm10      /* velzR */
    movsd   -324(%rbp), %xmm11      /* pR */
    movsd   -316(%rbp), %xmm12      /* gamcR */
    movsd   -308(%rbp), %xmm13      /* rhoeR */

    /* Tiny check */
    movsd   -8(%rbp), %xmm14        /* tiny */
    ucomisd %xmm14, %xmm0
    ja      .Ltiny_rL_ok
    ucomisd C_0_0(%rip), %xmm0
    jbe     .Ltiny_rL_ok
    jmp     .Lriemann_zero
.Ltiny_rL_ok:
    ucomisd %xmm14, %xmm7
    ja      .Ltiny_rR_ok
    ucomisd C_0_0(%rip), %xmm7
    jbe     .Ltiny_rR_ok
    jmp     .Lriemann_zero
.Ltiny_rR_ok:
    ucomisd %xmm14, %xmm4
    ja      .Ltiny_pL_ok
    ucomisd C_0_0(%rip), %xmm4
    jbe     .Ltiny_pL_ok
    jmp     .Lriemann_zero
.Ltiny_pL_ok:
    ucomisd %xmm14, %xmm11
    ja      .Ltiny_pR_ok
    ucomisd C_0_0(%rip), %xmm11
    jbe     .Ltiny_pR_ok
    jmp     .Lriemann_zero
.Ltiny_pR_ok:

    /* cL = sqrt(gamcL * pL / rL) */
    movapd  %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14          /* cL */

    /* cR = sqrt(gamcR * pR / rR) */
    movapd  %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15          /* cR */

    /* SL = min(uL - cL, uR - cR) */
    movapd  %xmm1, %xmm5
    subsd   %xmm14, %xmm5
    movapd  %xmm8, %xmm6
    subsd   %xmm15, %xmm6
    ucomisd %xmm6, %xmm5
    jbe     .Lsl_done
    movapd  %xmm6, %xmm5
.Lsl_done:
    movsd   %xmm5, -80(%rbp)        /* SL */

    /* SR = max(uL + cL, uR + cR) */
    movapd  %xmm1, %xmm5
    addsd   %xmm14, %xmm5
    movapd  %xmm8, %xmm6
    addsd   %xmm15, %xmm6
    ucomisd %xmm6, %xmm5
    jae     .Lsr_done
    movapd  %xmm6, %xmm5
.Lsr_done:
    movsd   %xmm5, -88(%rbp)        /* SR */

    /* UL, FL */
    movapd  %xmm0, %xmm6            /* rL */
    movsd   %xmm6, -500(%rbp)       /* UL[0] */
    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, -492(%rbp)       /* UL[1] */
    movapd  %xmm6, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, -484(%rbp)       /* UL[2] */
    movapd  %xmm6, %xmm7
    mulsd   %xmm3, %xmm7
    movsd   %xmm7, -476(%rbp)       /* UL[3] */
    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm2, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   C_0_5(%rip), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -252(%rbp), %xmm8       /* rhoeL */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, -468(%rbp)       /* UL[4] */

    /* FL */
    movsd   -492(%rbp), %xmm7       /* FL[0] = rL*uL */
    movsd   %xmm7, -540(%rbp)
    movapd  %xmm7, %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, -532(%rbp)       /* FL[1] */
    movsd   -540(%rbp), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, -524(%rbp)       /* FL[2] */
    movsd   -540(%rbp), %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, -516(%rbp)       /* FL[3] */
    movsd   -468(%rbp), %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, -508(%rbp)       /* FL[4] */

    /* UR, FR */
    movapd  %xmm7, %xmm6            /* rR */
    movsd   %xmm6, -580(%rbp)       /* UR[0] */
    movapd  %xmm6, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   %xmm1, -572(%rbp)       /* UR[1] */
    movapd  %xmm6, %xmm1
    mulsd   %xmm9, %xmm1
    movsd   %xmm1, -564(%rbp)       /* UR[2] */
    movapd  %xmm6, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, -556(%rbp)       /* UR[3] */
    movapd  %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    movapd  %xmm9, %xmm2
    mulsd   %xmm9, %xmm2
    addsd   %xmm2, %xmm1
    movapd  %xmm10, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   C_0_5(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm13, %xmm1           /* rhoeR */
    movsd   %xmm1, -548(%rbp)       /* UR[4] */

    movsd   -572(%rbp), %xmm1       /* FR[0] */
    movsd   %xmm1, -620(%rbp)
    movapd  %xmm1, %xmm2
    mulsd   %xmm8, %xmm2
    addsd   %xmm11, %xmm2
    movsd   %xmm2, -612(%rbp)       /* FR[1] */
    movsd   -620(%rbp), %xmm2
    mulsd   %xmm9, %xmm2
    movsd   %xmm2, -604(%rbp)       /* FR[2] */
    movsd   -620(%rbp), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   %xmm2, -596(%rbp)       /* FR[3] */
    movsd   -548(%rbp), %xmm2
    addsd   %xmm11, %xmm2
    mulsd   %xmm8, %xmm2
    movsd   %xmm2, -588(%rbp)       /* FR[4] */

    /* HLL branch */
    movq    -48(%rbp), %rax
    testq   %rax, %rax
    jz      .Lnot_hll

    movsd   -80(%rbp), %xmm0        /* SL */
    ucomisd C_0_0(%rip), %xmm0
    jbe     .Lhll_sl_le_0
    /* SL > 0 -> FL */
    movsd   -540(%rbp), %xmm0; movsd %xmm0, -700(%rbp)
    movsd   -532(%rbp), %xmm0; movsd %xmm0, -692(%rbp)
    movsd   -524(%rbp), %xmm0; movsd %xmm0, -684(%rbp)
    movsd   -516(%rbp), %xmm0; movsd %xmm0, -676(%rbp)
    movsd   -508(%rbp), %xmm0; movsd %xmm0, -668(%rbp)
    jmp     .Lriemann_done

.Lhll_sl_le_0:
    movsd   -88(%rbp), %xmm0        /* SR */
    ucomisd C_0_0(%rip), %xmm0
    jae     .Lhll_sr_ge_0
    /* SR < 0 -> FR */
    movsd   -620(%rbp), %xmm0; movsd %xmm0, -700(%rbp)
    movsd   -612(%rbp), %xmm0; movsd %xmm0, -692(%rbp)
    movsd   -604(%rbp), %xmm0; movsd %xmm0, -684(%rbp)
    movsd   -596(%rbp), %xmm0; movsd %xmm0, -676(%rbp)
    movsd   -588(%rbp), %xmm0; movsd %xmm0, -668(%rbp)
    jmp     .Lriemann_done

.Lhll_sr_ge_0:
    /* F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
    movsd   -88(%rbp), %xmm0        /* SR */
    movsd   -80(%rbp), %xmm1        /* SL */
    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, -96(%rbp)        /* denom */
    xorl    %eax, %eax
.Lhll_loop:
    cmpl    $5, %eax
    jge     .Lriemann_done
    leaq    -540(%rbp,%rax,8), %rcx /* FL */
    leaq    -620(%rbp,%rax,8), %rdx /* FR */
    leaq    -500(%rbp,%rax,8), %rsi /* UL */
    leaq    -580(%rbp,%rax,8), %rdi /* UR */
    leaq    -700(%rbp,%rax,8), %r8  /* F */
    movsd   (%rcx), %xmm3
    movsd   (%rdx), %xmm4
    movsd   (%rsi), %xmm5
    movsd   (%rdi), %xmm6
    movsd   -88(%rbp), %xmm7        /* SR */
    movsd   -80(%rbp), %xmm8        /* SL */
    mulsd   %xmm7, %xmm3
    mulsd   %xmm8, %xmm4
    subsd   %xmm4, %xmm3
    movapd  %xmm6, %xmm4
    subsd   %xmm5, %xmm4
    mulsd   %xmm7, %xmm4
    mulsd   %xmm8, %xmm4
    addsd   %xmm4, %xmm3
    movsd   -96(%rbp), %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, (%r8)
    incl    %eax
    jmp     .Lhll_loop

.Lnot_hll:
    movsd   -80(%rbp), %xmm0        /* SL */
    ucomisd C_0_0(%rip), %xmm0
    jb      .Lsl_neg
    /* SL >= 0 -> FL */
    movsd   -540(%rbp), %xmm0; movsd %xmm0, -700(%rbp)
    movsd   -532(%rbp), %xmm0; movsd %xmm0, -692(%rbp)
    movsd   -524(%rbp), %xmm0; movsd %xmm0, -684(%rbp)
    movsd   -516(%rbp), %xmm0; movsd %xmm0, -676(%rbp)
    movsd   -508(%rbp), %xmm0; movsd %xmm0, -668(%rbp)
    jmp     .Lriemann_done

.Lsl_neg:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   -580(%rbp), %xmm0       /* rR */
    movsd   -572(%rbp), %xmm1       /* rR*uR */
    movsd   -88(%rbp), %xmm2        /* SR */
    movsd   -80(%rbp), %xmm3        /* SL */
    movsd   -500(%rbp), %xmm4       /* rL */
    movsd   -492(%rbp), %xmm5       /* rL*uL */
    movsd   -268(%rbp), %xmm6       /* pL */
    movsd   -324(%rbp), %xmm7       /* pR */
    movsd   -348(%rbp), %xmm8       /* uR */
    movsd   -292(%rbp), %xmm9       /* uL */

    movapd  %xmm2, %xmm10
    subsd   %xmm8, %xmm10           /* nR = SR - uR */
    movapd  %xmm3, %xmm11
    subsd   %xmm9, %xmm11           /* nL = SL - uL */

    movapd  %xmm1, %xmm12
    mulsd   %xmm10, %xmm12          /* rR*uR*nR */
    movapd  %xmm5, %xmm13
    mulsd   %xmm11, %xmm13          /* rL*uL*nL */
    subsd   %xmm13, %xmm12
    addsd   %xmm6, %xmm12
    subsd   %xmm7, %xmm12           /* Num */

    movapd  %xmm0, %xmm13
    mulsd   %xmm10, %xmm13          /* rR*nR */
    movapd  %xmm4, %xmm14
    mulsd   %xmm11, %xmm14          /* rL*nL */
    subsd   %xmm14, %xmm13          /* Den */

    divsd   %xmm13, %xmm12          /* qs */
    movsd   %xmm12, -104(%rbp)      /* qs */

    /* ps = rL * nL * (qs - uL) + pL */
    movapd  %xmm11, %xmm13          /* nL */
    movapd  %xmm12, %xmm14          /* qs */
    subsd   %xmm9, %xmm14           /* qs - uL */
    mulsd   %xmm14, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm6, %xmm13
    movsd   %xmm13, -112(%rbp)      /* ps */

    /* dL = SL - qs, dR = SR - qs */
    movapd  %xmm3, %xmm14
    subsd   %xmm12, %xmm14
    movsd   %xmm14, -120(%rbp)      /* dL */
    movapd  %xmm2, %xmm14
    subsd   %xmm12, %xmm14
    movsd   %xmm14, -128(%rbp)      /* dR */

    ucomisd C_0_0(%rip), %xmm12
    jb      .Lqs_neg

    /* qs >= 0 */
    /* S = SL, U = UL, FF = FL */
    movsd   -80(%rbp), %xmm0        /* S */
    /* US[0] = UL[0] * nL / dL */
    movsd   -500(%rbp), %xmm1
    movapd  %xmm11, %xmm2
    divsd   -120(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -660(%rbp)       /* US[0] */
    /* US[1] = US[0] * qs */
    movapd  %xmm2, %xmm1
    mulsd   -104(%rbp), %xmm1
    movsd   %xmm1, -652(%rbp)       /* US[1] */
    /* US[2] = UL[2] * nL / dL */
    movsd   -484(%rbp), %xmm1
    movapd  %xmm11, %xmm2
    divsd   -120(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -644(%rbp)
    /* US[3] = UL[3] * nL / dL */
    movsd   -476(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -636(%rbp)
    /* US[4] = UL[4] * nL / dL + (ps*qs - pL*uL) / dL */
    movsd   -468(%rbp), %xmm1
    movapd  %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -112(%rbp), %xmm4       /* ps */
    mulsd   -104(%rbp), %xmm4       /* ps*qs */
    movsd   -268(%rbp), %xmm5       /* pL */
    mulsd   %xmm9, %xmm5            /* pL*uL */
    subsd   %xmm5, %xmm4
    divsd   -120(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -628(%rbp)       /* US[4] */

    xorl    %eax, %eax
.Lriemann_loop1:
    cmpl    $5, %eax
    jge     .Lriemann_done
    leaq    -540(%rbp,%rax,8), %rcx /* FL */
    leaq    -500(%rbp,%rax,8), %rdx /* UL */
    leaq    -660(%rbp,%rax,8), %rsi /* US */
    leaq    -700(%rbp,%rax,8), %rdi /* F */
    movsd   (%rcx), %xmm0
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   -80(%rbp), %xmm2        /* S=SL */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdi)
    incl    %eax
    jmp     .Lriemann_loop1

.Lqs_neg:
    movsd   -88(%rbp), %xmm0        /* SR */
    ucomisd C_0_0(%rip), %xmm0
    jb      .Lsr_neg

    /* SR >= 0, qs < 0 */
    movsd   -88(%rbp), %xmm0        /* S = SR */
    /* US[0] = UR[0] * nR / dR */
    movsd   -580(%rbp), %xmm1
    movapd  %xmm10, %xmm2
    divsd   -128(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -660(%rbp)
    /* US[1] = US[0] * qs */
    movapd  %xmm2, %xmm1
    mulsd   -104(%rbp), %xmm1
    movsd   %xmm1, -652(%rbp)
    /* US[2] = UR[2] * nR / dR */
    movsd   -564(%rbp), %xmm1
    movapd  %xmm10, %xmm2
    divsd   -128(%rbp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, -644(%rbp)
    /* US[3] = UR[3] * nR / dR */
    movsd   -556(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -636(%rbp)
    /* US[4] = UR[4] * nR / dR + (ps*qs - pR*uR) / dR */
    movsd   -548(%rbp), %xmm1
    movapd  %xmm1, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   -112(%rbp), %xmm4       /* ps */
    mulsd   -104(%rbp), %xmm4       /* ps*qs */
    movsd   -324(%rbp), %xmm5       /* pR */
    mulsd   %xmm8, %xmm5            /* pR*uR */
    subsd   %xmm5, %xmm4
    divsd   -128(%rbp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, -628(%rbp)

    xorl    %eax, %eax
.Lriemann_loop2:
    cmpl    $5, %eax
    jge     .Lriemann_done
    leaq    -620(%rbp,%rax,8), %rcx /* FR */
    leaq    -580(%rbp,%rax,8), %rdx /* UR */
    leaq    -660(%rbp,%rax,8), %rsi /* US */
    leaq    -700(%rbp,%rax,8), %rdi /* F */
    movsd   (%rcx), %xmm0
    movsd   (%rdx), %xmm1
    movsd   (%rsi), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   -88(%rbp), %xmm2        /* S=SR */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdi)
    incl    %eax
    jmp     .Lriemann_loop2

.Lsr_neg:
    /* SR < 0 -> FR */
    movsd   -620(%rbp), %xmm0; movsd %xmm0, -700(%rbp)
    movsd   -612(%rbp), %xmm0; movsd %xmm0, -692(%rbp)
    movsd   -604(%rbp), %xmm0; movsd %xmm0, -684(%rbp)
    movsd   -596(%rbp), %xmm0; movsd %xmm0, -676(%rbp)
    movsd   -588(%rbp), %xmm0; movsd %xmm0, -668(%rbp)

.Lriemann_done:
    /* Flux at -700..-668 (5 doubles) */
    /* Artificial viscosity */
    leaq    3(%r10), %rcx           /* c-1+4 = c+3 */
    imulq   $56, %rcx
    addq    %r13, %rcx              /* a = Q(c-1) */
    leaq    4(%r10), %rdx           /* c+4 */
    imulq   $56, %rdx
    addq    %r13, %rdx              /* b = Q(c) */

    /* d = a[VELX] - b[VELX] */
    movsd   8(%rcx), %xmm0
    movsd   8(%rdx), %xmm1
    subsd   %xmm1, %xmm0
    ucomisd C_0_0(%rip), %xmm0
    jbe     .Lavisc_zero
    movsd   -32(%rbp), %xmm1        /* cvisc */
    mulsd   %xmm1, %xmm0
    jmp     .Lavisc_done
.Lavisc_zero:
    pxor    %xmm0, %xmm0
.Lavisc_done:
    movsd   %xmm0, -56(%rbp)        /* avisc */

    /* ea = a[DENS] * 0.5 * (vel^2) + a[RHOE] */
    movsd   (%rcx), %xmm1           /* a[DENS] */
    movsd   8(%rcx), %xmm2          /* a[VELX] */
    movsd   16(%rcx), %xmm3         /* a[VELY] */
    movsd   24(%rcx), %xmm4         /* a[VELZ] */
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   C_0_5(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   56(%rcx), %xmm1         /* a[RHOE] */
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -64(%rbp)        /* ea */

    /* eb */
    movsd   (%rdx), %xmm1
    movsd   8(%rdx), %xmm2
    movsd   16(%rdx), %xmm3
    movsd   24(%rdx), %xmm4
    movapd  %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   C_0_5(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   56(%rdx), %xmm1
    addsd   %xmm1, %xmm5
    movsd   %xmm5, -72(%rbp)        /* eb */

    /* F += avisc * diff */
    movsd   -56(%rbp), %xmm0        /* avisc */
    movsd   (%rcx), %xmm1
    movsd   (%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   -700(%rbp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -700(%rbp)

    movsd   (%rcx), %xmm1
    mulsd   8(%rcx), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   8(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   -56(%rbp), %xmm1
    movsd   -692(%rbp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -692(%rbp)

    movsd   (%rcx), %xmm1
    mulsd   16(%rcx), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   16(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   -56(%rbp), %xmm1
    movsd   -684(%rbp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -684(%rbp)

    movsd   (%rcx), %xmm1
    mulsd   24(%rcx), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   24(%rdx), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   -56(%rbp), %xmm1
    movsd   -676(%rbp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -676(%rbp)

    movsd   -64(%rbp), %xmm1        /* ea */
    subsd   -72(%rbp), %xmm1        /* eb */
    mulsd   -56(%rbp), %xmm1
    movsd   -668(%rbp), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -668(%rbp)

    /* Store flux */
    imulq   $40, %r10, %rax
    addq    %r15, %rax
    movsd   -700(%rbp), %xmm0; movsd %xmm0, (%rax)
    movsd   -692(%rbp), %xmm0; movsd %xmm0, 8(%rax)
    movsd   -684(%rbp), %xmm0; movsd %xmm0, 16(%rax)
    movsd   -676(%rbp), %xmm0; movsd %xmm0, 24(%rax)
    movsd   -668(%rbp), %xmm0; movsd %xmm0, 32(%rax)

.Lskip_riemann:
    /* prevp = qp (qp at -412) */
    movupd  -412(%rbp), %xmm0; movupd %xmm0, -300(%rbp)
    movupd  -404(%rbp), %xmm0; movupd %xmm0, -292(%rbp)
    movupd  -396(%rbp), %xmm0; movupd %xmm0, -284(%rbp)
    movupd  -388(%rbp), %xmm0; movupd %xmm0, -276(%rbp)
    movupd  -380(%rbp), %xmm0; movupd %xmm0, -268(%rbp)
    movupd  -372(%rbp), %xmm0; movupd %xmm0, -260(%rbp)
    movsd   -364(%rbp), %xmm0; movsd %xmm0, -252(%rbp)

    incq    %r10
    jmp     .Lmain_loop

.Lriemann_zero:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, -700(%rbp)
    movsd   %xmm0, -692(%rbp)
    movsd   %xmm0, -684(%rbp)
    movsd   %xmm0, -676(%rbp)
    movsd   %xmm0, -668(%rbp)
    jmp     .Lriemann_done

.Lmain_end:
    addq    $768, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spark_faceflux, .-spark_faceflux
