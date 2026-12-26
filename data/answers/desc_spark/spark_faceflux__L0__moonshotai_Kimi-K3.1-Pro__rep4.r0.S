    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

spark_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $768, %rsp

    movq    %rdi, %rbx              /* n */
    movq    %rsi, %r12              /* q */
    movq    %rdx, %r13              /* shock */
    movq    %rcx, %rbp              /* hybrid */
    movq    %r8,  %r14              /* flux */
    movsd   %xmm0, 408(%rsp)         /* tiny */
    movsd   %xmm1, 416(%rsp)         /* smalldens */
    movsd   %xmm2, 424(%rsp)         /* smallpres */
    movsd   %xmm3, 432(%rsp)         /* cvisc */

    /*
     * Stack layout:
     *     0: qm[7]          56: qp[7]         112: prevp[7]
     *   168: UL[5]         208: UR[5]         248: FL[5]
     *   288: FR[5]         328: US[5]
     *   448: flattening factor
     *   456..488: s0..s4
     *   496..512: b1..b3
     *   520: tau, 528..544: a1..a3, 552: inv
     *   560: up, 568: um, 576: hll flag
     *   592: cL, 600: cR, 608: SL, 616: SR
     *   624: SR-uR/nR, 632: SL-uL/nL
     *   640: qs, 648: dL, 656: dR, 664: ps
     *   672: S, 680: star numerator, 688: star denominator
     *   696: selected pressure, 704: selected velocity
     *   712: avisc, 720: ea, 728: eb
     */

    movq    $-1, %r15               /* c = -1 */

.Louter_loop:
    /* ------------------------- flattening(q, c) ------------------------- */
    movsd   .LC_one(%rip), %xmm15    /* m = 1.0 */
    leaq    -1(%r15), %r9            /* ii = c - 1 */
    leaq    2(%r15), %r10            /* first ii past the loop */

.Lflatten_loop:
    movq    %r9, %rax
    imulq   $56, %rax, %rax
    leaq    224(%r12,%rax), %r11     /* &Q(ii,0) */

    movsd   88(%r11), %xmm0          /* Q(ii+1,PRES) */
    subsd   -24(%r11), %xmm0         /* dp */
    movsd   144(%r11), %xmm1         /* Q(ii+2,PRES) */
    subsd   -80(%r11), %xmm1         /* dp2 */

    movapd  %xmm0, %xmm2
    andpd   .LC_abs(%rip), %xmm2     /* ad */
    movapd  %xmm1, %xmm3
    andpd   .LC_abs(%rip), %xmm3     /* ad2 */

    movsd   .LC_1em99(%rip), %xmm4
    movapd  %xmm3, %xmm5
    ucomisd %xmm4, %xmm3
    ja      .Lflat_denom_ready
    movapd  %xmm4, %xmm5
.Lflat_denom_ready:
    movapd  %xmm2, %xmm6
    divsd   %xmm5, %xmm6             /* beta */

    movsd   40(%r11), %xmm5          /* gamma */
    mulsd   32(%r11), %xmm5          /* gamma * pressure */
    movapd  %xmm2, %xmm7
    divsd   %xmm5, %xmm7             /* z */

    movsd   .LC_p85(%rip), %xmm0
    subsd   %xmm6, %xmm0
    movsd   .LC_p85(%rip), %xmm4
    subsd   .LC_p75(%rip), %xmm4     /* 0.85 - 0.75 */
    divsd   %xmm4, %xmm0
    minsd   .LC_one(%rip), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0             /* f */

    movsd   64(%r11), %xmm1          /* Q(ii+1,VELX) */
    ucomisd -48(%r11), %xmm1         /* compare Q(ii-1,VELX) */
    jp      .Lflat_not_compress
    jae     .Lflat_not_compress

    movsd   .LC_p75(%rip), %xmm1
    subsd   %xmm7, %xmm1
    divsd   .LC_half(%rip), %xmm1
    minsd   .LC_one(%rip), %xmm1     /* fz */
    maxsd   %xmm1, %xmm0             /* f = max(f,fz) */
    jmp     .Lflat_have_f

.Lflat_not_compress:
    movsd   .LC_one(%rip), %xmm0

.Lflat_have_f:
    minsd   %xmm0, %xmm15            /* m = min(m,f) */
    incq    %r9
    cmpq    %r10, %r9
    jne     .Lflatten_loop

    movsd   %xmm15, 448(%rsp)

    /* -------------------------- reconstruct ----------------------------- */
    movq    %r15, %rax
    imulq   $56, %rax, %rax
    leaq    224(%r12,%rax), %r9      /* &Q(c,0) */
    xorl    %r10d, %r10d             /* v = 0 */

.Lreconstruct_loop:
    movq    %r10, %r11
    salq    $3, %r11

    movsd   -112(%r9,%r11), %xmm0
    movsd   %xmm0, 456(%rsp)          /* s0 */
    movsd   -56(%r9,%r11), %xmm0
    movsd   %xmm0, 464(%rsp)          /* s1 */
    movsd   (%r9,%r11), %xmm0
    movsd   %xmm0, 472(%rsp)          /* s2 */
    movsd   56(%r9,%r11), %xmm0
    movsd   %xmm0, 480(%rsp)          /* s3 */
    movsd   112(%r9,%r11), %xmm0
    movsd   %xmm0, 488(%rsp)          /* s4 */

    /* b1 */
    movsd   456(%rsp), %xmm0
    movsd   464(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   472(%rsp), %xmm0         /* t */

    movsd   456(%rsp), %xmm1
    movsd   464(%rsp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   472(%rsp), %xmm2
    mulsd   .LC_three(%rip), %xmm2
    addsd   %xmm2, %xmm1             /* u */

    movapd  %xmm0, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_13_12(%rip), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   .LC_quarter(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 496(%rsp)

    /* b2 */
    movsd   464(%rsp), %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   480(%rsp), %xmm0         /* t */

    movsd   464(%rsp), %xmm1
    subsd   480(%rsp), %xmm1         /* u */

    movapd  %xmm0, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_13_12(%rip), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   .LC_quarter(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 504(%rsp)

    /* b3 */
    movsd   472(%rsp), %xmm0
    movsd   480(%rsp), %xmm1
    mulsd   .LC_two(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   488(%rsp), %xmm0         /* t */

    movsd   472(%rsp), %xmm1
    mulsd   .LC_three(%rip), %xmm1
    movsd   480(%rsp), %xmm2
    mulsd   .LC_four(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   488(%rsp), %xmm1         /* u */

    movapd  %xmm0, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   .LC_13_12(%rip), %xmm2
    movapd  %xmm1, %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   .LC_quarter(%rip), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 512(%rsp)

    /* tau and modified smoothness indicators */
    movsd   496(%rsp), %xmm0
    subsd   512(%rsp), %xmm0
    andpd   .LC_abs(%rip), %xmm0
    movsd   %xmm0, 520(%rsp)

    movsd   496(%rsp), %xmm0
    addsd   .LC_1em36(%rip), %xmm0
    movsd   520(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, 496(%rsp)

    movsd   504(%rsp), %xmm0
    addsd   .LC_1em36(%rip), %xmm0
    movsd   520(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, 504(%rsp)

    movsd   512(%rsp), %xmm0
    addsd   .LC_1em36(%rip), %xmm0
    movsd   520(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_one(%rip), %xmm1
    movsd   %xmm1, 512(%rsp)

    /* Weights for up: 0.1, 0.6, 0.3. */
    movsd   496(%rsp), %xmm0
    mulsd   .LC_p1(%rip), %xmm0
    movsd   %xmm0, 528(%rsp)
    movsd   504(%rsp), %xmm0
    mulsd   .LC_p6(%rip), %xmm0
    movsd   %xmm0, 536(%rsp)
    movsd   512(%rsp), %xmm0
    mulsd   .LC_p3(%rip), %xmm0
    movsd   %xmm0, 544(%rsp)

    movsd   528(%rsp), %xmm0
    addsd   536(%rsp), %xmm0
    addsd   544(%rsp), %xmm0
    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 552(%rsp)

    movsd   528(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)
    movsd   536(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)
    movsd   544(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 544(%rsp)

    /* First up polynomial. */
    movsd   456(%rsp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   464(%rsp), %xmm1
    mulsd   .LC_m7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   .LC_11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   528(%rsp), %xmm0
    movapd  %xmm0, %xmm4

    /* Second up polynomial. */
    movsd   464(%rsp), %xmm0
    mulsd   .LC_m1_6(%rip), %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   536(%rsp), %xmm0
    addsd   %xmm0, %xmm4

    /* Third up polynomial. */
    movsd   472(%rsp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   480(%rsp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   488(%rsp), %xmm1
    mulsd   .LC_m1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   544(%rsp), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 560(%rsp)

    /* Blend up with s2. */
    movsd   560(%rsp), %xmm0
    movsd   448(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .LC_one(%rip), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   472(%rsp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 560(%rsp)

    /* Weights for um: 0.3, 0.6, 0.1. */
    movsd   496(%rsp), %xmm0
    mulsd   .LC_p3(%rip), %xmm0
    movsd   %xmm0, 528(%rsp)
    movsd   504(%rsp), %xmm0
    mulsd   .LC_p6(%rip), %xmm0
    movsd   %xmm0, 536(%rsp)
    movsd   512(%rsp), %xmm0
    mulsd   .LC_p1(%rip), %xmm0
    movsd   %xmm0, 544(%rsp)

    movsd   528(%rsp), %xmm0
    addsd   536(%rsp), %xmm0
    addsd   544(%rsp), %xmm0
    movsd   .LC_one(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 552(%rsp)

    movsd   528(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 528(%rsp)
    movsd   536(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 536(%rsp)
    movsd   544(%rsp), %xmm0
    mulsd   552(%rsp), %xmm0
    movsd   %xmm0, 544(%rsp)

    /* First um polynomial. */
    movsd   456(%rsp), %xmm0
    mulsd   .LC_m1_6(%rip), %xmm0
    movsd   464(%rsp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   528(%rsp), %xmm0
    movapd  %xmm0, %xmm4

    /* Second um polynomial. */
    movsd   464(%rsp), %xmm0
    mulsd   .LC_2_6(%rip), %xmm0
    movsd   472(%rsp), %xmm1
    mulsd   .LC_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   480(%rsp), %xmm1
    mulsd   .LC_m1_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   536(%rsp), %xmm0
    addsd   %xmm0, %xmm4

    /* Third um polynomial. */
    movsd   472(%rsp), %xmm0
    mulsd   .LC_11_6(%rip), %xmm0
    movsd   480(%rsp), %xmm1
    mulsd   .LC_m7_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   488(%rsp), %xmm1
    mulsd   .LC_2_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   544(%rsp), %xmm0
    addsd   %xmm0, %xmm4
    movsd   %xmm4, 568(%rsp)

    /* Blend um with s2. */
    movsd   568(%rsp), %xmm0
    movsd   448(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   .LC_one(%rip), %xmm2
    subsd   %xmm1, %xmm2
    mulsd   472(%rsp), %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, 568(%rsp)

    /* Monotonicity test. */
    movsd   560(%rsp), %xmm0
    subsd   472(%rsp), %xmm0
    movsd   472(%rsp), %xmm1
    subsd   568(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lreconstruct_write
    ja      .Lreconstruct_write
    movsd   472(%rsp), %xmm0
    movsd   %xmm0, 560(%rsp)
    movsd   %xmm0, 568(%rsp)

.Lreconstruct_write:
    movsd   560(%rsp), %xmm0
    movsd   %xmm0, 56(%rsp,%r11)      /* qp[v] */
    movsd   568(%rsp), %xmm0
    movsd   %xmm0, (%rsp,%r11)        /* qm[v] */

    incq    %r10
    cmpq    $7, %r10
    jne     .Lreconstruct_loop

    /* Density and pressure floors. */
    movsd   56(%rsp), %xmm0
    ucomisd 416(%rsp), %xmm0
    jp      .Lclamp_qp_density_done
    jae     .Lclamp_qp_density_done
    movsd   416(%rsp), %xmm0
    movsd   %xmm0, 56(%rsp)
.Lclamp_qp_density_done:

    movsd   88(%rsp), %xmm0
    ucomisd 424(%rsp), %xmm0
    jp      .Lclamp_qp_pressure_done
    jae     .Lclamp_qp_pressure_done
    movsd   424(%rsp), %xmm0
    movsd   %xmm0, 88(%rsp)
.Lclamp_qp_pressure_done:

    movsd   (%rsp), %xmm0
    ucomisd 416(%rsp), %xmm0
    jp      .Lclamp_qm_density_done
    jae     .Lclamp_qm_density_done
    movsd   416(%rsp), %xmm0
    movsd   %xmm0, (%rsp)
.Lclamp_qm_density_done:

    movsd   32(%rsp), %xmm0
    ucomisd 424(%rsp), %xmm0
    jp      .Lclamp_qm_pressure_done
    jae     .Lclamp_qm_pressure_done
    movsd   424(%rsp), %xmm0
    movsd   %xmm0, 32(%rsp)
.Lclamp_qm_pressure_done:

    testq   %r15, %r15
    js      .Lcopy_prevp

    /* ---------------------------- Riemann ------------------------------- */
    imulq   $40, %r15, %r8
    addq    %r14, %r8                 /* F = flux + 5*c */

    movq    $0, 576(%rsp)
    testq   %rbp, %rbp
    je      .Lhll_flag_done
    movq    (%r13,%r15,8), %rax
    orq     8(%r13,%r15,8), %rax
    je      .Lhll_flag_done
    movq    $1, 576(%rsp)
.Lhll_flag_done:

    /* Small positive density/pressure test. */
    xorpd   %xmm15, %xmm15

    movsd   112(%rsp), %xmm0          /* rL */
    ucomisd %xmm15, %xmm0
    jbe     .Ltiny_rR
    ucomisd 408(%rsp), %xmm0
    jb      .Lriemann_zero
.Ltiny_rR:
    movsd   (%rsp), %xmm0             /* rR */
    ucomisd %xmm15, %xmm0
    jbe     .Ltiny_pL
    ucomisd 408(%rsp), %xmm0
    jb      .Lriemann_zero
.Ltiny_pL:
    movsd   144(%rsp), %xmm0          /* pL */
    ucomisd %xmm15, %xmm0
    jbe     .Ltiny_pR
    ucomisd 408(%rsp), %xmm0
    jb      .Lriemann_zero
.Ltiny_pR:
    movsd   32(%rsp), %xmm0           /* pR */
    ucomisd %xmm15, %xmm0
    jbe     .Ltiny_done
    ucomisd 408(%rsp), %xmm0
    jb      .Lriemann_zero
.Ltiny_done:

    /* Sound speeds and signal speeds. */
    movsd   152(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    divsd   112(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 592(%rsp)          /* cL */

    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   (%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 600(%rsp)          /* cR */

    movsd   120(%rsp), %xmm0
    subsd   592(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    subsd   600(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 608(%rsp)          /* SL */

    movsd   120(%rsp), %xmm0
    addsd   592(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    addsd   600(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 616(%rsp)          /* SR */

    /* UL and its kinetic energy. */
    movsd   112(%rsp), %xmm0          /* rL */
    movsd   %xmm0, 168(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   120(%rsp), %xmm1
    movsd   %xmm1, 176(%rsp)
    movsd   %xmm1, 248(%rsp)          /* FL[0] */
    movapd  %xmm0, %xmm2
    mulsd   128(%rsp), %xmm2
    movsd   %xmm2, 184(%rsp)
    movapd  %xmm0, %xmm2
    mulsd   136(%rsp), %xmm2
    movsd   %xmm2, 192(%rsp)

    movsd   120(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   128(%rsp), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   136(%rsp), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    mulsd   .LC_half(%rip), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   160(%rsp), %xmm0
    movsd   %xmm0, 200(%rsp)          /* UL[4] */

    /* UR and its kinetic energy. */
    movsd   (%rsp), %xmm0             /* rR */
    movsd   %xmm0, 208(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   %xmm1, 216(%rsp)
    movsd   %xmm1, 288(%rsp)          /* FR[0] */
    movapd  %xmm0, %xmm2
    mulsd   16(%rsp), %xmm2
    movsd   %xmm2, 224(%rsp)
    movapd  %xmm0, %xmm2
    mulsd   24(%rsp), %xmm2
    movsd   %xmm2, 232(%rsp)

    movsd   8(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    movsd   16(%rsp), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    movsd   24(%rsp), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    mulsd   .LC_half(%rip), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)          /* UR[4] */

    /* FL */
    movsd   248(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   120(%rsp), %xmm1
    addsd   144(%rsp), %xmm1
    movsd   %xmm1, 256(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   %xmm1, 264(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   136(%rsp), %xmm1
    movsd   %xmm1, 272(%rsp)
    movsd   200(%rsp), %xmm1
    addsd   144(%rsp), %xmm1
    mulsd   120(%rsp), %xmm1
    movsd   %xmm1, 280(%rsp)

    /* FR */
    movsd   288(%rsp), %xmm0
    movapd  %xmm0, %xmm1
    mulsd   8(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 296(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   16(%rsp), %xmm1
    movsd   %xmm1, 304(%rsp)
    movapd  %xmm0, %xmm1
    mulsd   24(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)
    movsd   240(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   %xmm1, 320(%rsp)

    cmpq    $0, 576(%rsp)
    je      .Lnon_hll

    /* HLL branch. */
    movsd   608(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_fl

    movsd   616(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jp      .Lhll_formula
    jb      .Lcopy_fr

.Lhll_formula:
    xorl    %r9d, %r9d
.Lhll_loop:
    movq    %r9, %r11
    salq    $3, %r11

    movsd   616(%rsp), %xmm0
    mulsd   248(%rsp,%r11), %xmm0     /* SR * FL[v] */
    movsd   608(%rsp), %xmm1
    mulsd   288(%rsp,%r11), %xmm1     /* SL * FR[v] */
    subsd   %xmm1, %xmm0

    movsd   616(%rsp), %xmm2
    mulsd   608(%rsp), %xmm2          /* SR * SL */
    movsd   208(%rsp,%r11), %xmm3
    subsd   168(%rsp,%r11), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    movsd   616(%rsp), %xmm4
    subsd   608(%rsp), %xmm4
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%r8,%r11)

    incq    %r9
    cmpq    $5, %r9
    jne     .Lhll_loop
    jmp     .Lviscosity

.Lnon_hll:
    movsd   608(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lcopy_fl

    /* Contact-wave speed qs. */
    movsd   616(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   %xmm0, 624(%rsp)          /* SR-uR = nR */

    movsd   608(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    movsd   %xmm0, 632(%rsp)          /* SL-uL = nL */

    movsd   288(%rsp), %xmm0
    mulsd   624(%rsp), %xmm0
    movsd   248(%rsp), %xmm1
    mulsd   632(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   144(%rsp), %xmm0
    subsd   32(%rsp), %xmm0

    movsd   (%rsp), %xmm1
    mulsd   624(%rsp), %xmm1
    movsd   112(%rsp), %xmm2
    mulsd   632(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 640(%rsp)          /* qs */

    movsd   608(%rsp), %xmm0
    subsd   640(%rsp), %xmm0
    movsd   %xmm0, 648(%rsp)          /* dL */
    movsd   616(%rsp), %xmm0
    subsd   640(%rsp), %xmm0
    movsd   %xmm0, 656(%rsp)          /* dR */

    movsd   640(%rsp), %xmm0
    subsd   120(%rsp), %xmm0
    movsd   112(%rsp), %xmm1
    mulsd   632(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   144(%rsp), %xmm0
    movsd   %xmm0, 664(%rsp)          /* ps */

    movsd   640(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lstar_left

    movsd   616(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lstar_right
    jmp     .Lcopy_fr

.Lstar_left:
    movsd   608(%rsp), %xmm0
    movsd   %xmm0, 672(%rsp)          /* S = SL */
    movsd   632(%rsp), %xmm0
    movsd   %xmm0, 680(%rsp)          /* nL */
    movsd   648(%rsp), %xmm0
    movsd   %xmm0, 688(%rsp)          /* dL */
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 696(%rsp)          /* pL */
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 704(%rsp)          /* uL */
    leaq    168(%rsp), %r9            /* UL */
    leaq    248(%rsp), %r10           /* FL */
    jmp     .Lstar_common

.Lstar_right:
    movsd   616(%rsp), %xmm0
    movsd   %xmm0, 672(%rsp)          /* S = SR */
    movsd   624(%rsp), %xmm0
    movsd   %xmm0, 680(%rsp)          /* nR */
    movsd   656(%rsp), %xmm0
    movsd   %xmm0, 688(%rsp)          /* dR */
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 696(%rsp)          /* pR */
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 704(%rsp)          /* uR */
    leaq    208(%rsp), %r9            /* UR */
    leaq    288(%rsp), %r10           /* FR */

.Lstar_common:
    movsd   (%r9), %xmm0
    mulsd   680(%rsp), %xmm0
    divsd   688(%rsp), %xmm0
    movsd   %xmm0, 328(%rsp)          /* US[0] */
    mulsd   640(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)          /* US[1] */

    movsd   16(%r9), %xmm0
    mulsd   680(%rsp), %xmm0
    divsd   688(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)          /* US[2] */

    movsd   24(%r9), %xmm0
    mulsd   680(%rsp), %xmm0
    divsd   688(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)          /* US[3] */

    movsd   32(%r9), %xmm0
    mulsd   680(%rsp), %xmm0
    divsd   688(%rsp), %xmm0
    movsd   664(%rsp), %xmm1
    mulsd   640(%rsp), %xmm1          /* ps * qs */
    movsd   696(%rsp), %xmm2
    mulsd   704(%rsp), %xmm2          /* p*u */
    subsd   %xmm2, %xmm1
    divsd   688(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)          /* US[4] */

    xorl    %eax, %eax
.Lstar_flux_loop:
    movsd   328(%rsp,%rax), %xmm0
    subsd   (%r9,%rax), %xmm0
    mulsd   672(%rsp), %xmm0
    addsd   (%r10,%rax), %xmm0
    movsd   %xmm0, (%r8,%rax)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lstar_flux_loop
    jmp     .Lviscosity

.Lcopy_fl:
    movups  248(%rsp), %xmm0
    movups  %xmm0, (%r8)
    movups  264(%rsp), %xmm0
    movups  %xmm0, 16(%r8)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lviscosity

.Lcopy_fr:
    movups  288(%rsp), %xmm0
    movups  %xmm0, (%r8)
    movups  304(%rsp), %xmm0
    movups  %xmm0, 16(%r8)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 32(%r8)
    jmp     .Lviscosity

.Lriemann_zero:
    xorpd   %xmm0, %xmm0
    movups  %xmm0, (%r8)
    movups  %xmm0, 16(%r8)
    movsd   %xmm0, 32(%r8)

    /* ------------------------ Artificial viscosity ---------------------- */
.Lviscosity:
    movq    %r15, %rax
    imulq   $56, %rax, %rax
    leaq    224(%r12,%rax), %r9       /* b = &Q(c,0); a = b-56 */

    movsd   -48(%r9), %xmm0           /* a[VELX] */
    subsd   8(%r9), %xmm0             /* d = a[VELX]-b[VELX] */
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm1, %xmm0
    jbe     .Lavisc_ready
    movapd  %xmm0, %xmm2
.Lavisc_ready:
    mulsd   432(%rsp), %xmm2
    movsd   %xmm2, 712(%rsp)          /* avisc */

    /* ea */
    movsd   -48(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -40(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -32(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -56(%r9), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -8(%r9), %xmm1
    movsd   %xmm1, 720(%rsp)

    /* eb */
    movsd   8(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r9), %xmm1
    mulsd   .LC_half(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%r9), %xmm1
    movsd   %xmm1, 728(%rsp)

    /* Mass flux. */
    movsd   -56(%r9), %xmm0
    subsd   (%r9), %xmm0
    mulsd   712(%rsp), %xmm0
    addsd   (%r8), %xmm0
    movsd   %xmm0, (%r8)

    /* x-momentum flux. */
    movsd   -56(%r9), %xmm0
    mulsd   -48(%r9), %xmm0
    movsd   (%r9), %xmm1
    mulsd   8(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   712(%rsp), %xmm0
    addsd   8(%r8), %xmm0
    movsd   %xmm0, 8(%r8)

    /* y-momentum flux. */
    movsd   -56(%r9), %xmm0
    mulsd   -40(%r9), %xmm0
    movsd   (%r9), %xmm1
    mulsd   16(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   712(%rsp), %xmm0
    addsd   16(%r8), %xmm0
    movsd   %xmm0, 16(%r8)

    /* z-momentum flux. */
    movsd   -56(%r9), %xmm0
    mulsd   -32(%r9), %xmm0
    movsd   (%r9), %xmm1
    mulsd   24(%r9), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   712(%rsp), %xmm0
    addsd   24(%r8), %xmm0
    movsd   %xmm0, 24(%r8)

    /* Energy flux. */
    movsd   720(%rsp), %xmm0
    subsd   728(%rsp), %xmm0
    mulsd   712(%rsp), %xmm0
    addsd   32(%r8), %xmm0
    movsd   %xmm0, 32(%r8)

.Lcopy_prevp:
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 112(%rsp)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 120(%rsp)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 136(%rsp)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)

    incq    %r15
    cmpq    %rbx, %r15
    jle     .Louter_loop

    addq    $768, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .p2align 4
.LC_abs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .p2align 3
.LC_one:
    .double 1.0
.LC_two:
    .double 2.0
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
.LC_half:
    .double 0.5
.LC_quarter:
    .double 0.25
.LC_p1:
    .double 0.1
.LC_p3:
    .double 0.3
.LC_p6:
    .double 0.6
.LC_p75:
    .double 0.75
.LC_p85:
    .double 0.85
.LC_1em99:
    .double 1.0e-99
.LC_1em36:
    .double 1.0e-36
.LC_13_12:
    .double 1.083333333333333333333333333333
.LC_2_6:
    .double 0.333333333333333333333333333333
.LC_m7_6:
    .double -1.166666666666666666666666666667
.LC_11_6:
    .double 1.833333333333333333333333333333
.LC_m1_6:
    .double -0.166666666666666666666666666667
.LC_5_6:
    .double 0.833333333333333333333333333333

    .section .note.GNU-stack,"",@progbits
