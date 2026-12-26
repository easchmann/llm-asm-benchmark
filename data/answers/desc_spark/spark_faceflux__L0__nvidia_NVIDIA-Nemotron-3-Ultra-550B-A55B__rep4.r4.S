.section .rodata
.align 32
.Lconst_1:        .double 1.0
.Lconst_0p85:     .double 0.85
.Lconst_0p75:     .double 0.75
.Lconst_0p1:      .double 0.1
.Lconst_0p5:      .double 0.5
.Lconst_1e_99:    .double 1e-99
.Lconst_1e_36:    .double 1e-36
.Lconst_13_12:    .double 1.0833333333333333
.Lconst_0p25:     .double 0.25
.Lconst_0p6:      .double 0.6
.Lconst_0p3:      .double 0.3
.Lconst_0p1c:     .double 0.1
.Lconst_2_6:      .double 0.3333333333333333
.Lconst_7_6:      .double 1.1666666666666667
.Lconst_11_6:     .double 1.8333333333333333
.Lconst_1_6:      .double 0.16666666666666666
.Lconst_5_6:      .double 0.8333333333333333
.Lconst_m1_6:     .double -0.16666666666666666
.Lconst_m7_6:     .double -1.1666666666666667
.Lconst_m11_6:    .double -1.8333333333333333
.Lconst_3:        .double 3.0
.Lconst_4:        .double 4.0
.Lconst_2:        .double 2.0
.Lconst_0:        .double 0.0
.Labs_mask:       .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp          /* stack space for locals, 16-byte aligned */

    /* Save arguments */
    movq    %rdi, %r12           /* n */
    movq    %rsi, %r13           /* q */
    movq    %rdx, %r14           /* shock */
    movq    %rcx, %r15           /* hybrid */
    movsd   %xmm0, -8(%rbp)      /* tiny */
    movsd   %xmm1, -16(%rbp)     /* smalldens */
    movsd   %xmm2, -24(%rbp)     /* smallpres */
    movsd   %xmm3, -32(%rbp)     /* cvisc */
    movq    %r8, -40(%rbp)       /* flux */

    /* Initialize loop index c = -1 */
    movq    $-1, %rbx

.Lloop_c:
    cmpq    %r12, %rbx
    jg      .Lloop_end

    /* ========== flattening(q, c) ========== */
    /* m = 1.0 in %xmm4 */
    movsd   .Lconst_1(%rip), %xmm4

    /* ii = c-1 */
    movq    %rbx, %rax
    subq    $1, %rax
    jmp     .Lflattening_start

.Lflattening_next:
    addq    $1, %rax                     /* ii++ */
.Lflattening_start:
    movq    %rbx, %rcx
    addq    $1, %rcx                     /* c+1 */
    cmpq    %rcx, %rax
    jg      .Lflattening_done            /* ii > c+1 ? */

    /* base = 56*ii + 224 */
    leaq    (%rax,%rax,4), %rdx          /* 5*ii */
    leaq    (%rdx,%rax,2), %rdx          /* 7*ii */
    leaq    224(%rdx), %rdx              /* 56*ii + 224 */

    /* dp = Q(ii+1, PRES) - Q(ii-1, PRES) */
    movsd   88(%r13,%rdx), %xmm2         /* Q(ii+1, PRES) */
    movsd   -24(%r13,%rdx), %xmm3        /* Q(ii-1, PRES) */
    vsubsd  %xmm3, %xmm2, %xmm2          /* dp */

    /* dp2 = Q(ii+2, PRES) - Q(ii-2, PRES) */
    movsd   144(%r13,%rdx), %xmm5        /* Q(ii+2, PRES) */
    movsd   -80(%r13,%rdx), %xmm6        /* Q(ii-2, PRES) */
    vsubsd  %xmm6, %xmm5, %xmm5          /* dp2 */

    /* ad = fabs(dp), ad2 = fabs(dp2) */
    vandpd  .Labs_mask(%rip), %xmm2, %xmm2
    vandpd  .Labs_mask(%rip), %xmm5, %xmm5

    /* ad2 = max(ad2, 1e-99) */
    vmaxsd  .Lconst_1e_99(%rip), %xmm5, %xmm5

    /* beta = ad / ad2 */
    vdivsd  %xmm5, %xmm2, %xmm2

    /* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
    movsd   40(%r13,%rdx), %xmm3         /* GAMC */
    movsd   32(%r13,%rdx), %xmm0         /* PRES */
    vmulsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm3, %xmm2, %xmm3          /* z in %xmm3 */

    /* f = (0.85 - beta) / 0.1 */
    vsubsd  %xmm2, .Lconst_0p85(%rip), %xmm2
    vdivsd  .Lconst_0p1(%rip), %xmm2, %xmm2

    /* clamp f to [0,1] */
    vmaxsd  .Lconst_0(%rip), %xmm2, %xmm2
    vminpd  .Lconst_1(%rip), %xmm2, %xmm2

    /* if Q(ii+1, VELX) < Q(ii-1, VELX) */
    movsd   64(%r13,%rdx), %xmm5         /* Q(ii+1, VELX) */
    movsd   -48(%r13,%rdx), %xmm6        /* Q(ii-1, VELX) */
    vucomisd %xmm5, %xmm6
    jae     .Lflattening_no_fz

    /* fz = (0.75 - z) / 0.5 */
    vsubsd  %xmm3, .Lconst_0p75(%rip), %xmm3
    vdivsd  .Lconst_0p5(%rip), %xmm3, %xmm3
    vmaxsd  .Lconst_0(%rip), %xmm3, %xmm3
    vminpd  .Lconst_1(%rip), %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2          /* f = max(f, fz) */
    jmp     .Lflattening_update_m

.Lflattening_no_fz:
    movsd   .Lconst_1(%rip), %xmm2       /* f = 1.0 */

.Lflattening_update_m:
    vminpd  %xmm2, %xmm4, %xmm4          /* m = min(m, f) */
    jmp     .Lflattening_next

.Lflattening_done:
    movsd   %xmm4, -232(%rbp)            /* save f */

    /* ========== reconstruct(q, c, f, smalldens, smallpres, qm, qp) ========== */
    /* Compute base addresses for cells c-2, c-1, c, c+1, c+2 */
    movq    %rbx, %r10
    leaq    (%r10,%r10,4), %r10
    leaq    (%r10,%r10,2), %r10
    leaq    224(%r10), %r10              /* base_c = 56*c + 224 in %r10 */
    leaq    -112(%r10), %r11             /* base_c_m2 */
    leaq    -56(%r10), %r12              /* base_c_m1 */
    leaq    56(%r10), %r8                /* base_c_p1 */
    leaq    112(%r10), %r9               /* base_c_p2 */

    xorq    %rcx, %rcx                   /* v = 0 */

.Lreconstruct_v_loop:
    movq    %rcx, %rsi
    shlq    $3, %rsi                     /* v*8 */

    /* s0 = Q(c-2, v) */
    movsd   (%r11, %rsi), %xmm0
    /* s1 = Q(c-1, v) */
    movsd   (%r12, %rsi), %xmm1
    /* s2 = Q(c, v) */
    movsd   (%r10, %rsi), %xmm2
    /* s3 = Q(c+1, v) */
    movsd   (%r8, %rsi), %xmm3
    /* s4 = Q(c+2, v) */
    movsd   (%r9, %rsi), %xmm4

    /* b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2 */
    vmovsd  %xmm1, %xmm5
    vaddsd  %xmm1, %xmm5, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5          /* t */
    vmulsd  .Lconst_4(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmulsd  .Lconst_3(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6          /* u */
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .Lconst_13_12(%rip), %xmm5, %xmm5
    vmulsd  .Lconst_0p25(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5          /* b1 in %xmm5 */

    /* b2: t = s1 - 2*s2 + s3; u = s1 - s3 */
    vmovsd  %xmm2, %xmm6
    vaddsd  %xmm2, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6          /* t */
    vsubsd  %xmm3, %xmm1, %xmm7          /* u */
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .Lconst_13_12(%rip), %xmm6, %xmm6
    vmulsd  .Lconst_0p25(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6          /* b2 in %xmm6 */

    /* b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4 */
    vmovsd  %xmm3, %xmm7
    vaddsd  %xmm3, %xmm7, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7          /* t */
    vmulsd  .Lconst_3(%rip), %xmm2, %xmm8
    vmulsd  .Lconst_4(%rip), %xmm3, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8          /* u */
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .Lconst_13_12(%rip), %xmm7, %xmm7
    vmulsd  .Lconst_0p25(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7          /* b3 in %xmm7 */

    /* tau = |b1 - b3| */
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .Labs_mask(%rip), %xmm8, %xmm8

    /* b1 = 1 + tau/(b1+1e-36) */
    vaddsd  .Lconst_1e_36(%rip), %xmm5, %xmm5
    vdivsd  %xmm5, %xmm8, %xmm5
    vaddsd  .Lconst_1(%rip), %xmm5, %xmm5

    /* b2 = 1 + tau/(b2+1e-36) */
    vaddsd  .Lconst_1e_36(%rip), %xmm6, %xmm6
    vdivsd  %xmm6, %xmm8, %xmm6
    vaddsd  .Lconst_1(%rip), %xmm6, %xmm6

    /* b3 = 1 + tau/(b3+1e-36) */
    vaddsd  .Lconst_1e_36(%rip), %xmm7, %xmm7
    vdivsd  %xmm7, %xmm8, %xmm7
    vaddsd  .Lconst_1(%rip), %xmm7, %xmm7

    /* a1 = 0.1*b1; a2 = 0.6*b2; a3 = 0.3*b3 */
    vmulsd  .Lconst_0p1c(%rip), %xmm5, %xmm5
    vmulsd  .Lconst_0p6(%rip), %xmm6, %xmm6
    vmulsd  .Lconst_0p3(%rip), %xmm7, %xmm7

    /* inv = 1/(a1+a2+a3) */
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    vdivsd  %xmm5, .Lconst_1(%rip), %xmm5

    /* Save a1,a2,a3,inv to stack (temporary slots) */
    movsd   %xmm5, -300(%rbp)   /* inv */
    movsd   %xmm5, -308(%rbp)   /* a1 (overwritten) */
    movsd   %xmm6, -316(%rbp)   /* a2 */
    movsd   %xmm7, -324(%rbp)   /* a3 */

    /* up = inv * (a1*term1 + a2*term2 + a3*term3) */
    /* term1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    vmulsd  .Lconst_2_6(%rip), %xmm0, %xmm8
    vmulsd  .Lconst_m7_6(%rip), %xmm1, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  .Lconst_11_6(%rip), %xmm2, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8

    /* term2 = -1/6*s1 +5/6*s2 +2/6*s3 */
    vmulsd  .Lconst_m1_6(%rip), %xmm1, %xmm9
    vmulsd  .Lconst_5_6(%rip), %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .Lconst_2_6(%rip), %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    /* term3 = 2/6*s2 +5/6*s3 -1/6*s4 */
    vmulsd  .Lconst_2_6(%rip), %xmm2, %xmm10
    vmulsd  .Lconst_5_6(%rip), %xmm3, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  .Lconst_m1_6(%rip), %xmm4, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    movsd   -308(%rbp), %xmm5   /* a1 */
    movsd   -316(%rbp), %xmm6   /* a2 */
    movsd   -324(%rbp), %xmm7   /* a3 */
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm6, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    movsd   -300(%rbp), %xmm5   /* inv */
    vmulsd  %xmm5, %xmm8, %xmm8

    /* up = f*up + (1-f)*s2 */
    movsd   -232(%rbp), %xmm5
    vmulsd  %xmm5, %xmm8, %xmm8
    vsubsd  %xmm5, .Lconst_1(%rip), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm8, %xmm8   /* up in %xmm8 */

    /* um = inv * (a1*term1m + a2*term2m + a3*term3m) */
    /* term1m = -1/6*s0 +5/6*s1 +2/6*s2 */
    vmulsd  .Lconst_m1_6(%rip), %xmm0, %xmm9
    vmulsd  .Lconst_5_6(%rip), %xmm1, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .Lconst_2_6(%rip), %xmm2, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9

    /* term2m = 2/6*s1 +5/6*s2 -1/6*s3 */
    vmulsd  .Lconst_2_6(%rip), %xmm1, %xmm10
    vmulsd  .Lconst_5_6(%rip), %xmm2, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmulsd  .Lconst_m1_6(%rip), %xmm3, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10

    /* term3m = 11/6*s2 -7/6*s3 +2/6*s4 */
    vmulsd  .Lconst_11_6(%rip), %xmm2, %xmm11
    vmulsd  .Lconst_m7_6(%rip), %xmm3, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmulsd  .Lconst_2_6(%rip), %xmm4, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11

    movsd   -308(%rbp), %xmm5
    movsd   -316(%rbp), %xmm6
    movsd   -324(%rbp), %xmm7
    vmulsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm11, %xmm11
    vaddsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm11, %xmm9, %xmm9
    movsd   -300(%rbp), %xmm5
    vmulsd  %xmm5, %xmm9, %xmm9

    /* um = f*um + (1-f)*s2 */
    movsd   -232(%rbp), %xmm5
    vmulsd  %xmm5, %xmm9, %xmm9
    vsubsd  %xmm5, .Lconst_1(%rip), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm9, %xmm9   /* um in %xmm9 */

    /* if ((up-s2)*(s2-um) <= 0) clamp */
    vsubsd  %xmm2, %xmm8, %xmm10
    vsubsd  %xmm9, %xmm2, %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10
    vucomisd .Lconst_0(%rip), %xmm10
    jbe     .Lreconstruct_clamp
    jmp     .Lreconstruct_store

.Lreconstruct_clamp:
    vmovsd  %xmm2, %xmm8
    vmovsd  %xmm2, %xmm9

.Lreconstruct_store:
    movsd   %xmm8, -224(%rbp,%rcx,8)   /* qp[v] */
    movsd   %xmm9, -168(%rbp,%rcx,8)   /* qm[v] */

    addq    $1, %rcx
    cmpq    $7, %rcx
    jl      .Lreconstruct_v_loop

    /* clamp density and pressure */
    movsd   -224(%rbp), %xmm0
    movsd   -16(%rbp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, -224(%rbp)

    movsd   -192(%rbp), %xmm0   /* qp[4] */
    movsd   -24(%rbp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, -192(%rbp)

    movsd   -168(%rbp), %xmm0
    movsd   -16(%rbp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, -168(%rbp)

    movsd   -136(%rbp), %xmm0   /* qm[4] */
    movsd   -24(%rbp), %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, -136(%rbp)

    /* ========== if (c >= 0) riemann + viscosity ========== */
    testq   %rbx, %rbx
    jl      .Lskip_riemann

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    %r15, %rax
    testq   %rax, %rax
    jz      .Lhll_false
    movq    %r14, %rdx
    movb    (%rdx,%rbx,8), %al
    testb   %al, %al
    jnz     .Lhll_true
    movb    8(%rdx,%rbx,8), %al
    testb   %al, %al
    jz      .Lhll_false
.Lhll_true:
    movq    $1, %rax
    jmp     .Lhll_done
.Lhll_false:
    xorq    %rax, %rax
.Lhll_done:
    movq    %rax, -48(%rbp)    /* hll_flag */

    /* Riemann solver with L=prevp (-112), R=qm (-168) */
    /* Load L */
    movsd   -112(%rbp), %xmm0       /* rL */
    movsd   -104(%rbp), %xmm1       /* uL */
    movsd   -96(%rbp), %xmm2        /* vL */
    movsd   -88(%rbp), %xmm3        /* wL */
    movsd   -80(%rbp), %xmm4        /* pL */
    movsd   -72(%rbp), %xmm5        /* gL */
    movsd   -64(%rbp), %xmm6        /* eL */
    /* Load R */
    movsd   -168(%rbp), %xmm7       /* rR */
    movsd   -160(%rbp), %xmm8       /* uR */
    movsd   -152(%rbp), %xmm9       /* vR */
    movsd   -144(%rbp), %xmm10      /* wR */
    movsd   -136(%rbp), %xmm11      /* pR */
    movsd   -128(%rbp), %xmm12      /* gR */
    movsd   -120(%rbp), %xmm13      /* eR */

    /* tiny check */
    movsd   -8(%rbp), %xmm14
    vcomisd %xmm14, %xmm0
    jbe     .Lcheck_rR
    vcomisd .Lconst_0(%rip), %xmm0
    jbe     .Lriemann_zero
.Lcheck_rR:
    vcomisd %xmm14, %xmm7
    jbe     .Lcheck_pL
    vcomisd .Lconst_0(%rip), %xmm7
    jbe     .Lriemann_zero
.Lcheck_pL:
    vcomisd %xmm14, %xmm4
    jbe     .Lcheck_pR
    vcomisd .Lconst_0(%rip), %xmm4
    jbe     .Lriemann_zero
.Lcheck_pR:
    vcomisd %xmm14, %xmm11
    jbe     .Lriemann_compute
    vcomisd .Lconst_0(%rip), %xmm11
    jbe     .Lriemann_zero

.Lriemann_zero:
    /* zero flux */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    vxorpd  %xmm0, %xmm0, %xmm0
    movapd  %xmm0, (%rax)
    movapd  %xmm0, 16(%rax)
    movsd   %xmm0, 32(%rax)
    jmp     .Lviscosity

.Lriemann_compute:
    /* cL = sqrt(gL * pL / rL) */
    vmulsd  %xmm4, %xmm5, %xmm5
    vdivsd  %xmm0, %xmm5, %xmm5
    vsqrtsd %xmm5, %xmm5
    movsd   %xmm5, -500(%rbp)   /* cL */

    /* cR = sqrt(gR * pR / rR) */
    vmulsd  %xmm11, %xmm12, %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12
    vsqrtsd %xmm12, %xmm12
    movsd   %xmm12, -508(%rbp)  /* cR */

    /* SL = min(uL-cL, uR-cR) */
    vsubsd  %xmm5, %xmm1, %xmm5
    vsubsd  %xmm12, %xmm8, %xmm12
    vminpd  %xmm12, %xmm5, %xmm5
    movsd   %xmm5, -516(%rbp)   /* SL */

    /* SR = max(uL+cL, uR+cR) */
    movsd   -500(%rbp), %xmm5
    movsd   -508(%rbp), %xmm12
    vaddsd  %xmm5, %xmm1, %xmm5
    vaddsd  %xmm12, %xmm8, %xmm12
    vmaxpd  %xmm12, %xmm5, %xmm5
    movsd   %xmm5, -524(%rbp)   /* SR */

    /* u2L = uL^2+vL^2+wL^2 */
    vmulsd  %xmm1, %xmm1, %xmm5
    vmulsd  %xmm2, %xmm2, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    movsd   %xmm5, -532(%rbp)   /* u2L */

    /* u2R */
    vmulsd  %xmm8, %xmm8, %xmm5
    vmulsd  %xmm9, %xmm9, %xmm6
    vmulsd  %xmm10, %xmm10, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm7, %xmm5, %xmm5
    movsd   %xmm5, -540(%rbp)   /* u2R */

    /* UL[5] at -636 */
    movsd   %xmm0, -636(%rbp)
    vmulsd  %xmm0, %xmm1, %xmm5
    movsd   %xmm5, -628(%rbp)
    vmulsd  %xmm0, %xmm2, %xmm5
    movsd   %xmm5, -620(%rbp)
    vmulsd  %xmm0, %xmm3, %xmm5
    movsd   %xmm5, -612(%rbp)
    vmulsd  .Lconst_0p5(%rip), %xmm0, %xmm5
    vmulsd  -532(%rbp), %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    movsd   %xmm5, -604(%rbp)

    /* UR[5] at -676 */
    movsd   %xmm7, -676(%rbp)
    vmulsd  %xmm7, %xmm8, %xmm5
    movsd   %xmm5, -668(%rbp)
    vmulsd  %xmm7, %xmm9, %xmm5
    movsd   %xmm5, -660(%rbp)
    vmulsd  %xmm7, %xmm10, %xmm5
    movsd   %xmm5, -652(%rbp)
    vmulsd  .Lconst_0p5(%rip), %xmm7, %xmm5
    vmulsd  -540(%rbp), %xmm5, %xmm5
    vaddsd  %xmm13, %xmm5, %xmm5
    movsd   %xmm5, -644(%rbp)

    /* FL[5] at -716 */
    movsd   -628(%rbp), %xmm5
    movsd   %xmm5, -716(%rbp)
    vmulsd  %xmm5, %xmm1, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    movsd   %xmm6, -708(%rbp)
    vmulsd  %xmm5, %xmm2, %xmm6
    movsd   %xmm6, -700(%rbp)
    vmulsd  %xmm5, %xmm3, %xmm6
    movsd   %xmm6, -692(%rbp)
    vaddsd  %xmm4, -604(%rbp), %xmm6
    vmulsd  %xmm6, %xmm1, %xmm6
    movsd   %xmm6, -684(%rbp)

    /* FR[5] at -756 */
    movsd   -668(%rbp), %xmm5
    movsd   %xmm5, -756(%rbp)
    vmulsd  %xmm5, %xmm8, %xmm6
    vaddsd  %xmm11, %xmm6, %xmm6
    movsd   %xmm6, -748(%rbp)
    vmulsd  %xmm5, %xmm9, %xmm6
    movsd   %xmm6, -740(%rbp)
    vmulsd  %xmm5, %xmm10, %xmm6
    movsd   %xmm6, -732(%rbp)
    vaddsd  %xmm11, -644(%rbp), %xmm6
    vmulsd  %xmm6, %xmm8, %xmm6
    movsd   %xmm6, -724(%rbp)

    /* Check hll */
    movq    -48(%rbp), %rax
    testq   %rax, %rax
    jz      .Lriemann_exact

    /* HLL branch */
    movsd   -516(%rbp), %xmm5   /* SL */
    vcomisd .Lconst_0(%rip), %xmm5
    jbe     .Lhll_check_SR
    /* SL > 0 -> F = FL */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movapd  -716(%rbp), %xmm0
    movapd  -700(%rbp), %xmm1
    movsd   -684(%rbp), %xmm2
    movapd  %xmm0, (%rax)
    movapd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lviscosity

.Lhll_check_SR:
    movsd   -524(%rbp), %xmm5   /* SR */
    vcomisd %xmm5, .Lconst_0(%rip)
    jbe     .Lhll_else
    /* SR < 0 -> F = FR */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movapd  -756(%rbp), %xmm0
    movapd  -740(%rbp), %xmm1
    movsd   -724(%rbp), %xmm2
    movapd  %xmm0, (%rax)
    movapd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lviscosity

.Lhll_else:
    /* F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   -524(%rbp), %xmm5   /* SR */
    movsd   -516(%rbp), %xmm6   /* SL */
    vsubsd  %xmm6, %xmm5, %xmm7 /* denom */
    xorq    %rcx, %rcx
.Lhll_loop:
    movsd   -716(%rbp,%rcx,8), %xmm0   /* FL */
    movsd   -756(%rbp,%rcx,8), %xmm1   /* FR */
    movsd   -676(%rbp,%rcx,8), %xmm2   /* UR */
    movsd   -636(%rbp,%rcx,8), %xmm3   /* UL */
    vmulsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm6, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vsubsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm5, %xmm6, %xmm1
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movsd   %xmm0, (%rax,%rcx,8)
    addq    $1, %rcx
    cmpq    $5, %rcx
    jl      .Lhll_loop
    jmp     .Lviscosity

.Lriemann_exact:
    /* Exact Riemann solver */
    movsd   -516(%rbp), %xmm5   /* SL */
    vcomisd .Lconst_0(%rip), %xmm5
    jb      .Lexact_cont
    /* SL >= 0 -> F = FL */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movapd  -716(%rbp), %xmm0
    movapd  -700(%rbp), %xmm1
    movsd   -684(%rbp), %xmm2
    movapd  %xmm0, (%rax)
    movapd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lviscosity

.Lexact_cont:
    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   -524(%rbp), %xmm5   /* SR */
    movsd   -516(%rbp), %xmm6   /* SL */
    vsubsd  %xmm8, %xmm5, %xmm5     /* SR-uR */
    vsubsd  %xmm1, %xmm6, %xmm6     /* SL-uL */
    vmulsd  %xmm7, %xmm5, %xmm7     /* rR*(SR-uR) */
    vmulsd  %xmm0, %xmm6, %xmm6     /* rL*(SL-uL) */
    vsubsd  %xmm6, %xmm7, %xmm7     /* denom */
    /* numerator */
    vmulsd  %xmm8, %xmm5, %xmm5     /* uR*(SR-uR) */
    vmulsd  %xmm7, %xmm5, %xmm5     /* rR*uR*(SR-uR) */
    vmulsd  %xmm1, %xmm6, %xmm6     /* uL*(SL-uL) */
    vmulsd  %xmm0, %xmm6, %xmm6     /* rL*uL*(SL-uL) */
    vsubsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vsubsd  %xmm11, %xmm5, %xmm5
    vdivsd  %xmm7, %xmm5, %xmm5
    movsd   %xmm5, -548(%rbp)   /* qs */

    /* nL = SL-uL, dL = SL-qs */
    movsd   -516(%rbp), %xmm5
    movsd   -548(%rbp), %xmm6
    vsubsd  %xmm1, %xmm5, %xmm5
    movsd   %xmm5, -564(%rbp)   /* nL */
    movsd   -516(%rbp), %xmm5
    vsubsd  %xmm6, %xmm5, %xmm5
    movsd   %xmm5, -572(%rbp)   /* dL */

    /* nR = SR-uR, dR = SR-qs */
    movsd   -524(%rbp), %xmm5
    vsubsd  %xmm8, %xmm5, %xmm5
    movsd   %xmm5, -580(%rbp)   /* nR */
    movsd   -524(%rbp), %xmm5
    vsubsd  %xmm6, %xmm5, %xmm5
    movsd   %xmm5, -588(%rbp)   /* dR */

    /* ps = rL*nL*(qs-uL) + pL */
    movsd   -548(%rbp), %xmm5
    vsubsd  %xmm1, %xmm5, %xmm5
    vmulsd  -564(%rbp), %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, -556(%rbp)   /* ps */

    /* qs >= 0 ? */
    movsd   -548(%rbp), %xmm5
    vcomisd .Lconst_0(%rip), %xmm5
    jb      .Lcheck_SR_ge_0
    /* qs >= 0 */
    movq    $1, %rax            /* S = SL */
    movsd   -516(%rbp), %xmm5
    movsd   %xmm5, -596(%rbp)   /* S */
    /* US = [UL[0]*nL/dL, US[0]*qs, UL[2]*nL/dL, UL[3]*nL/dL, UL[4]*nL/dL + (ps*qs - pL*uL)/dL] */
    movsd   -636(%rbp), %xmm0   /* UL[0] */
    movsd   -564(%rbp), %xmm6   /* nL */
    movsd   -572(%rbp), %xmm7   /* dL */
    vdivsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm0
    movsd   %xmm0, -796(%rbp)   /* US[0] */
    vmulsd  -548(%rbp), %xmm0, %xmm0
    movsd   %xmm0, -788(%rbp)   /* US[1] */
    movsd   -620(%rbp), %xmm0   /* UL[2] */
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   %xmm0, -780(%rbp)   /* US[2] */
    movsd   -612(%rbp), %xmm0   /* UL[3] */
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   %xmm0, -772(%rbp)   /* US[3] */
    movsd   -604(%rbp), %xmm0   /* UL[4] */
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   -556(%rbp), %xmm5   /* ps */
    vmulsd  -548(%rbp), %xmm5, %xmm5
    vmulsd  %xmm4, %xmm1, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  -572(%rbp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    movsd   %xmm0, -764(%rbp)   /* US[4] */
    /* FF = FL, U = UL */
    jmp     .Lcompute_F

.Lcheck_SR_ge_0:
    movsd   -524(%rbp), %xmm5
    vcomisd .Lconst_0(%rip), %xmm5
    jb      .Lexact_FR
    /* SR >= 0 */
    movq    $2, %rax            /* S = SR */
    movsd   -524(%rbp), %xmm5
    movsd   %xmm5, -596(%rbp)
    /* US from UR */
    movsd   -676(%rbp), %xmm0   /* UR[0] */
    movsd   -580(%rbp), %xmm6   /* nR */
    movsd   -588(%rbp), %xmm7   /* dR */
    vdivsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm0
    movsd   %xmm0, -796(%rbp)
    vmulsd  -548(%rbp), %xmm0, %xmm0
    movsd   %xmm0, -788(%rbp)
    movsd   -660(%rbp), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   %xmm0, -780(%rbp)
    movsd   -652(%rbp), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   %xmm0, -772(%rbp)
    movsd   -644(%rbp), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    movsd   -556(%rbp), %xmm5
    vmulsd  -548(%rbp), %xmm5, %xmm5
    vmulsd  %xmm11, %xmm8, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vdivsd  -588(%rbp), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    movsd   %xmm0, -764(%rbp)
    jmp     .Lcompute_F

.Lexact_FR:
    /* F = FR */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movapd  -756(%rbp), %xmm0
    movapd  -740(%rbp), %xmm1
    movsd   -724(%rbp), %xmm2
    movapd  %xmm0, (%rax)
    movapd  %xmm1, 16(%rax)
    movsd   %xmm2, 32(%rax)
    jmp     .Lviscosity

.Lcompute_F:
    /* F = FF + S*(US - U) */
    /* S in -596, US at -796, U = UL if S=SL else UR */
    cmpq    $1, %rax
    je      .Luse_UL
    cmpq    $2, %rax
    je      .Luse_UR
    /* should not happen */
    jmp     .Lviscosity

.Luse_UL:
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movsd   -596(%rbp), %xmm5   /* S */
    xorq    %rcx, %rcx
.Lexact_loop_UL:
    movsd   -716(%rbp,%rcx,8), %xmm0   /* FF = FL */
    movsd   -796(%rbp,%rcx,8), %xmm1   /* US */
    movsd   -636(%rbp,%rcx,8), %xmm2   /* U = UL */
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rax,%rcx,8)
    addq    $1, %rcx
    cmpq    $5, %rcx
    jl      .Lexact_loop_UL
    jmp     .Lviscosity

.Luse_UR:
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax
    movsd   -596(%rbp), %xmm5
    xorq    %rcx, %rcx
.LExact_loop_UR:
    movsd   -756(%rbp,%rcx,8), %xmm0   /* FF = FR */
    movsd   -796(%rbp,%rcx,8), %xmm1   /* US */
    movsd   -676(%rbp,%rcx,8), %xmm2   /* U = UR */
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rax,%rcx,8)
    addq    $1, %rcx
    cmpq    $5, %rcx
    jl      .LExact_loop_UR
    jmp     .Lviscosity

.Lviscosity:
    /* Artificial viscosity */
    /* a = Q(c-1), b = Q(c) */
    movq    %rbx, %rax
    leaq    (%rax,%rax,4), %rdx
    leaq    (%rdx,%rax,2), %rdx
    leaq    224(%rdx), %rdx   /* base_c = 56*c + 224 */
    /* a = cell c-1: base_c - 56 */
    /* b = cell c: base_c */
    /* load a */
    movsd   -56(%r13,%rdx), %xmm0       /* a[DENS] */
    movsd   -48(%r13,%rdx), %xmm1       /* a[VELX] */
    movsd   -40(%r13,%rdx), %xmm2       /* a[VELY] */
    movsd   -32(%r13,%rdx), %xmm3       /* a[VELZ] */
    movsd   -24(%r13,%rdx), %xmm4       /* a[PRES] */
    movsd   -8(%r13,%rdx), %xmm5        /* a[RHOE] */
    /* load b */
    movsd   (%r13,%rdx), %xmm6          /* b[DENS] */
    movsd   8(%r13,%rdx), %xmm7         /* b[VELX] */
    movsd   16(%r13,%rdx), %xmm8        /* b[VELY] */
    movsd   24(%r13,%rdx), %xmm9        /* b[VELZ] */
    movsd   32(%r13,%rdx), %xmm10       /* b[PRES] */
    movsd   48(%r13,%rdx), %xmm11       /* b[RHOE] */

    /* d = -(b[VELX] - a[VELX]) */
    vsubsd  %xmm1, %xmm7, %xmm12
    vsubsd  %xmm12, .Lconst_0(%rip), %xmm12
    /* avisc = cvisc * max(d, 0) */
    movsd   -32(%rbp), %xmm13
    vmaxsd  .Lconst_0(%rip), %xmm12, %xmm12
    vmulsd  %xmm13, %xmm12, %xmm12

    /* ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE] */
    vmulsd  %xmm1, %xmm1, %xmm13
    vmulsd  %xmm2, %xmm2, %xmm14
    vmulsd  %xmm3, %xmm3, %xmm15
    vaddsd  %xmm14, %xmm13, %xmm13
    vaddsd  %xmm15, %xmm13, %xmm13
    vmulsd  .Lconst_0p5(%rip), %xmm13, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vaddsd  %xmm5, %xmm13, %xmm13

    /* eb */
    vmulsd  %xmm7, %xmm7, %xmm14
    vmulsd  %xmm8, %xmm8, %xmm15
    vmulsd  %xmm9, %xmm9, %xmm1
    vaddsd  %xmm15, %xmm14, %xmm14
    vaddsd  %xmm1, %xmm14, %xmm14
    vmulsd  .Lconst_0p5(%rip), %xmm14, %xmm14
    vmulsd  %xmm6, %xmm14, %xmm14
    vaddsd  %xmm11, %xmm14, %xmm14

    /* Flux address */
    movq    -40(%rbp), %rax
    leaq    (%rax,%rbx,8), %rax
    leaq    (%rax,%rbx,4), %rax

    /* F[0] += avisc*(a[DENS]-b[DENS]) */
    vsubsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    movsd   %xmm0, (%rax)

    /* F[1] += avisc*(a[DENS]*a[VELX] - b[DENS]*b[VELX]) */
    movsd   -56(%r13,%rdx), %xmm0
    movsd   -48(%r13,%rdx), %xmm1
    movsd   (%r13,%rdx), %xmm6
    movsd   8(%r13,%rdx), %xmm7
    vmulsd  %xmm0, %xmm1, %xmm0
    vmulsd  %xmm6, %xmm7, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    movsd   %xmm0, 8(%rax)

    /* F[2] += avisc*(a[DENS]*a[VELY] - b[DENS]*b[VELY]) */
    movsd   -56(%r13,%rdx), %xmm0
    movsd   -40(%r13,%rdx), %xmm1
    movsd   (%r13,%rdx), %xmm6
    movsd   16(%r13,%rdx), %xmm7
    vmulsd  %xmm0, %xmm1, %xmm0
    vmulsd  %xmm6, %xmm7, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  16(%rax), %xmm0, %xmm0
    movsd   %xmm0, 16(%rax)

    /* F[3] += avisc*(a[DENS]*a[VELZ] - b[DENS]*b[VELZ]) */
    movsd   -56(%r13,%rdx), %xmm0
    movsd   -32(%r13,%rdx), %xmm1
    movsd   (%r13,%rdx), %xmm6
    movsd   24(%r13,%rdx), %xmm7
    vmulsd  %xmm0, %xmm1, %xmm0
    vmulsd  %xmm6, %xmm7, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  24(%rax), %xmm0, %xmm0
    movsd   %xmm0, 24(%rax)

    /* F[4] += avisc*(ea - eb) */
    vsubsd  %xmm14, %xmm13, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vaddsd  32(%rax), %xmm0, %xmm0
    movsd   %xmm0, 32(%rax)

.Lskip_riemann:
    /* prevp = qp */
    movq    $7, %rcx
    leaq    -224(%rbp), %rsi   /* qp */
    leaq    -112(%rbp), %rdi   /* prevp */
    rep movsq                  /* copy 7 doubles (56 bytes) */

    addq    $1, %rbx
    jmp     .Lloop_c

.Lloop_end:
    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
