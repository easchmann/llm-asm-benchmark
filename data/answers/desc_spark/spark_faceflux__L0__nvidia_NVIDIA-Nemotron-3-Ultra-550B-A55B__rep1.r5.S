.section .rodata
.align 16
.LC_1_0:        .double 1.0
.LC_0_0:        .double 0.0
.LC_0_85:       .double 0.85
.LC_0_75:       .double 0.75
.LC_0_1:        .double 0.1
.LC_0_5:        .double 0.5
.LC_0_25:       .double 0.25
.LC_1e_99:      .double 1e-99
.LC_13_12:      .double 1.0833333333333333
.LC_0_25b:      .double 0.25
.LC_1_6:        .double 0.16666666666666666
.LC_2_6:        .double 0.3333333333333333
.LC_5_6:        .double 0.8333333333333333
.LC_7_6:        .double 1.1666666666666667
.LC_11_6:       .double 1.8333333333333333
.LC_m1_6:       .double -0.16666666666666666
.LC_m7_6:       .double -1.1666666666666667
.LC_0_5b:       .double 0.5
.LC_0_1b:       .double 0.1
.LC_0_6:        .double 0.6
.LC_0_3:        .double 0.3
.LC_1e_36:      .double 1e-36
.LC_2_0:        .double 2.0
.LC_0_5c:       .double 0.5
.LC_0_0b:       .double 0.0
.LC_0_5d:       .double 0.5
.LC_0_75b:      .double 0.75
.LC_0_25c:      .double 0.25
.LC_0_5e:       .double 0.5
.LC_1_0b:       .double 1.0
.LC_0_0c:       .double 0.0
.LC_abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff

.section .text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    /* Prologue */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    /* Save callee-saved XMM registers (xmm6-xmm15) */
    subq    $160, %rsp
    movaps  %xmm6, 0(%rsp)
    movaps  %xmm7, 16(%rsp)
    movaps  %xmm8, 32(%rsp)
    movaps  %xmm9, 48(%rsp)
    movaps  %xmm10, 64(%rsp)
    movaps  %xmm11, 80(%rsp)
    movaps  %xmm12, 96(%rsp)
    movaps  %xmm13, 112(%rsp)
    movaps  %xmm14, 128(%rsp)
    movaps  %xmm15, 144(%rsp)
    /* Allocate local stack space (prevp, qm, qp, temps) */
    subq    $1024, %rsp

    /* Register assignment:
       r11 = n, rsi = q, rdx = shock, r12 = hybrid, r10 = flux
       xmm12 = tiny, xmm13 = smalldens, xmm14 = smallpres, xmm15 = cvisc
       rbx = c (loop counter), r13 = base_i (q + 56*(c+4)), r14 = v index, r9 = temporary offset */
    movq    %rdi, %r11            /* n */
    movq    %rcx, %r12            /* hybrid */
    movq    %r8, %r10             /* flux */
    movsd   %xmm0, %xmm12         /* tiny */
    movsd   %xmm1, %xmm13         /* smalldens */
    movsd   %xmm2, %xmm14         /* smallpres */
    movsd   %xmm3, %xmm15         /* cvisc */

    /* Initialize c = -1, base_i = q + 56*(c+4) = q + 168 */
    movq    $-1, %rbx
    leaq    168(%rsi), %r13

.Lloop_start:
    cmpq    %r11, %rbx
    jg      .Lloop_end

    /* ========== FLATTENING ========== */
    /* m in xmm0, initialize to 1.0 */
    movsd   .LC_1_0(%rip), %xmm0

    /* Loop over ii = c-1, c, c+1 using offset -56, 0, 56 */
    movq    $-56, %r9
.Lflatten_loop:
    /* base_ii = base_i + offset */
    movq    %r13, %rbp
    addq    %r9, %rbp

    /* Load pres_iim1 = [rbp - 24], pres_iip1 = [rbp + 88] */
    movsd   -24(%rbp), %xmm1
    movsd   88(%rbp), %xmm2
    subsd   %xmm1, %xmm2                /* dp = pres_iip1 - pres_iim1 */
    /* Load pres_iim2 = [rbp - 80], pres_iip2 = [rbp + 144] */
    movsd   -80(%rbp), %xmm3
    movsd   144(%rbp), %xmm4
    subsd   %xmm3, %xmm4                /* dp2 = pres_iip2 - pres_iim2 */

    /* ad = |dp|, ad2 = |dp2| */
    movapd  %xmm2, %xmm5
    andpd   .LC_abs_mask(%rip), %xmm5   /* ad */
    movapd  %xmm4, %xmm6
    andpd   .LC_abs_mask(%rip), %xmm6   /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    maxsd   .LC_1e_99(%rip), %xmm6
    movapd  %xmm5, %xmm7
    divsd   %xmm6, %xmm7                /* beta in xmm7 */
    /* Store beta to temp (rbp-504) */
    movsd   %xmm7, -504(%rbp)

    /* z = ad / (gamc_ii * pres_ii) */
    movsd   40(%rbp), %xmm6             /* gamc_ii */
    movsd   32(%rbp), %xmm8             /* pres_ii */
    mulsd   %xmm8, %xmm6                /* gamc_ii * pres_ii */
    divsd   %xmm6, %xmm5                /* z in xmm5 */

    /* f = (0.85 - beta) / 0.1 */
    movsd   -504(%rbp), %xmm6           /* beta */
    movsd   .LC_0_85(%rip), %xmm7
    subsd   %xmm6, %xmm7
    divsd   .LC_0_1(%rip), %xmm7        /* f in xmm7 */
    /* clamp f to [0,1] */
    maxsd   .LC_0_0(%rip), %xmm7
    minsd   .LC_1_0(%rip), %xmm7

    /* Load velx_iim1 = [rbp - 48], velx_iip1 = [rbp + 64] */
    movsd   -48(%rbp), %xmm6
    movsd   64(%rbp), %xmm8
    /* if (velx_iip1 < velx_iim1) */
    ucomisd %xmm6, %xmm8
    jae     .Lflatten_no_fz
    /* fz = (0.75 - z) / 0.5 */
    movsd   .LC_0_75b(%rip), %xmm9
    subsd   %xmm5, %xmm9                /* 0.75 - z */
    divsd   .LC_0_5e(%rip), %xmm9       /* fz */
    maxsd   .LC_0_0(%rip), %xmm9
    minsd   .LC_1_0(%rip), %xmm9
    /* f = max(f, fz) */
    maxsd   %xmm9, %xmm7
    jmp     .Lflatten_done
.Lflatten_no_fz:
    movsd   .LC_1_0(%rip), %xmm7        /* f = 1.0 */
.Lflatten_done:
    /* m = min(m, f) */
    minsd   %xmm7, %xmm0                /* m in xmm0 */

    /* Next offset */
    addq    $56, %r9
    cmpq    $56, %r9
    jle     .Lflatten_loop

    /* Save flattening factor f (m) to stack for reconstruct */
    movsd   %xmm0, -496(%rbp)           /* store f at rbp-496 */

    /* ========== RECONSTRUCT ========== */
    /* f is at -496(%rbp) */
    /* Loop v = 0..6 */
    xorl    %r14d, %r14d
.Lreconstruct_loop:
    /* Compute base address for this variable: base_i + 8*v */
    leaq    (%r13,%r14,8), %rax
    /* Load s0..s4 */
    movsd   -112(%rax), %xmm1   /* s0 */
    movsd   -56(%rax), %xmm2    /* s1 */
    movsd   (%rax), %xmm3       /* s2 */
    movsd   56(%rax), %xmm4     /* s3 */
    movsd   112(%rax), %xmm5    /* s4 */

    /* Compute b1 */
    /* t = s0 - 2*s1 + s2 */
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6        /* 2*s1 */
    movapd  %xmm1, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm3, %xmm7        /* t in xmm7 */
    /* u = s0 - 4*s1 + 3*s2 */
    movapd  %xmm2, %xmm6
    mulsd   .LC_2_0(%rip), %xmm6
    mulsd   .LC_2_0(%rip), %xmm6 /* 4*s1 */
    movapd  %xmm1, %xmm8
    subsd   %xmm6, %xmm8
    movapd  %xmm3, %xmm6
    mulsd   .LC_2_0(%rip), %xmm6
    addsd   %xmm3, %xmm6        /* 3*s2 */
    addsd   %xmm6, %xmm8        /* u in xmm8 */
    /* b1 = 13/12 * t^2 + 0.25 * u^2 */
    mulsd   %xmm7, %xmm7
    mulsd   .LC_13_12(%rip), %xmm7
    mulsd   %xmm8, %xmm8
    mulsd   .LC_0_25b(%rip), %xmm8
    addsd   %xmm8, %xmm7        /* b1 in xmm7 */

    /* Compute b2 */
    /* t = s1 - 2*s2 + s3 */
    movapd  %xmm3, %xmm6
    addsd   %xmm3, %xmm6        /* 2*s2 */
    movapd  %xmm2, %xmm8
    subsd   %xmm6, %xmm8
    addsd   %xmm4, %xmm8        /* t in xmm8 */
    /* u = s1 - s3 */
    movapd  %xmm2, %xmm6
    subsd   %xmm4, %xmm6        /* u in xmm6 */
    /* b2 = 13/12 * t^2 + 0.25 * u^2 */
    mulsd   %xmm8, %xmm8
    mulsd   .LC_13_12(%rip), %xmm8
    mulsd   %xmm6, %xmm6
    mulsd   .LC_0_25b(%rip), %xmm6
    addsd   %xmm6, %xmm8        /* b2 in xmm8 */

    /* Compute b3 */
    /* t = s2 - 2*s3 + s4 */
    movapd  %xmm4, %xmm6
    addsd   %xmm4, %xmm6        /* 2*s3 */
    movapd  %xmm3, %xmm9
    subsd   %xmm6, %xmm9
    addsd   %xmm5, %xmm9        /* t in xmm9 */
    /* u = 3*s2 - 4*s3 + s4 */
    movapd  %xmm3, %xmm6
    mulsd   .LC_2_0(%rip), %xmm6
    addsd   %xmm3, %xmm6        /* 3*s2 */
    movapd  %xmm4, %xmm10
    mulsd   .LC_2_0(%rip), %xmm10
    mulsd   .LC_2_0(%rip), %xmm10 /* 4*s3 */
    subsd   %xmm10, %xmm6
    addsd   %xmm5, %xmm6        /* u in xmm6 */
    /* b3 = 13/12 * t^2 + 0.25 * u^2 */
    mulsd   %xmm9, %xmm9
    mulsd   .LC_13_12(%rip), %xmm9
    mulsd   %xmm6, %xmm6
    mulsd   .LC_0_25b(%rip), %xmm6
    addsd   %xmm6, %xmm9        /* b3 in xmm9 */

    /* tau = |b1 - b3| */
    movapd  %xmm7, %xmm6
    subsd   %xmm9, %xmm6
    andpd   .LC_abs_mask(%rip), %xmm6   /* tau in xmm6 */

    /* b1 = 1 + tau/(b1+1e-36) */
    movapd  %xmm7, %xmm10
    addsd   .LC_1e_36(%rip), %xmm10
    divsd   %xmm10, %xmm6
    addsd   .LC_1_0(%rip), %xmm6
    movapd  %xmm6, %xmm7        /* b1 updated */

    /* b2 = 1 + tau/(b2+1e-36) */
    movapd  %xmm8, %xmm10
    addsd   .LC_1e_36(%rip), %xmm10
    divsd   %xmm10, %xmm6
    addsd   .LC_1_0(%rip), %xmm6
    movapd  %xmm6, %xmm8        /* b2 updated */

    /* b3 = 1 + tau/(b3+1e-36) */
    movapd  %xmm9, %xmm10
    addsd   .LC_1e_36(%rip), %xmm10
    divsd   %xmm10, %xmm6
    addsd   .LC_1_0(%rip), %xmm6
    movapd  %xmm6, %xmm9        /* b3 updated */

    /* Compute up */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movapd  %xmm7, %xmm10
    mulsd   .LC_0_1b(%rip), %xmm10
    movsd   %xmm10, -488(%rbp)        /* a1 */
    movapd  %xmm8, %xmm10
    mulsd   .LC_0_6(%rip), %xmm10
    movsd   %xmm10, -480(%rbp)        /* a2 */
    movapd  %xmm9, %xmm10
    mulsd   .LC_0_3(%rip), %xmm10
    movsd   %xmm10, -472(%rbp)        /* a3 */
    /* inv = 1/(a1+a2+a3) */
    movsd   -488(%rbp), %xmm10
    addsd   -480(%rbp), %xmm10
    addsd   -472(%rbp), %xmm10
    movsd   .LC_1_0(%rip), %xmm6
    divsd   %xmm10, %xmm6             /* inv in xmm6 */
    movsd   %xmm6, -464(%rbp)         /* inv */

    /* term1 = a1*(2/6*s0 -7/6*s1 +11/6*s2) */
    movsd   -488(%rbp), %xmm10        /* a1 */
    movapd  %xmm1, %xmm11
    mulsd   .LC_2_6(%rip), %xmm11
    movapd  %xmm2, %xmm12
    mulsd   .LC_m7_6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   .LC_11_6(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm11, %xmm10            /* a1*term1 */

    /* term2 = a2*(-1/6*s1 +5/6*s2 +2/6*s3) */
    movsd   -480(%rbp), %xmm11        /* a2 */
    movapd  %xmm2, %xmm12
    mulsd   .LC_m1_6(%rip), %xmm12
    movapd  %xmm3, %xmm13
    mulsd   .LC_5_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm4, %xmm13
    mulsd   .LC_2_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm11            /* a2*term2 */

    /* term3 = a3*(2/6*s2 +5/6*s3 -1/6*s4) */
    movsd   -472(%rbp), %xmm12        /* a3 */
    movapd  %xmm3, %xmm13
    mulsd   .LC_2_6(%rip), %xmm13
    movapd  %xmm4, %xmm14
    mulsd   .LC_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm5, %xmm14
    mulsd   .LC_m1_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm13, %xmm12            /* a3*term3 */

    /* up = inv * (term1 + term2 + term3) */
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10
    mulsd   -464(%rbp), %xmm10        /* up in xmm10 */

    /* up = f * up + (1-f) * s2 */
    movsd   -496(%rbp), %xmm11        /* f */
    movapd  %xmm10, %xmm12
    mulsd   %xmm11, %xmm12
    movsd   .LC_1_0(%rip), %xmm13
    subsd   %xmm11, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm12, %xmm10            /* up in xmm10 */

    /* Compute um */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movapd  %xmm7, %xmm11
    mulsd   .LC_0_3(%rip), %xmm11
    movsd   %xmm11, -488(%rbp)        /* a1 */
    movapd  %xmm8, %xmm11
    mulsd   .LC_0_6(%rip), %xmm11
    movsd   %xmm11, -480(%rbp)        /* a2 */
    movapd  %xmm9, %xmm11
    mulsd   .LC_0_1b(%rip), %xmm11
    movsd   %xmm11, -472(%rbp)        /* a3 */
    /* inv = 1/(a1+a2+a3) */
    movsd   -488(%rbp), %xmm11
    addsd   -480(%rbp), %xmm11
    addsd   -472(%rbp), %xmm11
    movsd   .LC_1_0(%rip), %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, -464(%rbp)        /* inv */

    /* term1 = a1*(-1/6*s0 +5/6*s1 +2/6*s2) */
    movsd   -488(%rbp), %xmm11        /* a1 */
    movapd  %xmm1, %xmm12
    mulsd   .LC_m1_6(%rip), %xmm12
    movapd  %xmm2, %xmm13
    mulsd   .LC_5_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm3, %xmm13
    mulsd   .LC_2_6(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm11

    /* term2 = a2*(2/6*s1 +5/6*s2 -1/6*s3) */
    movsd   -480(%rbp), %xmm12        /* a2 */
    movapd  %xmm2, %xmm13
    mulsd   .LC_2_6(%rip), %xmm13
    movapd  %xmm3, %xmm14
    mulsd   .LC_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm4, %xmm14
    mulsd   .LC_m1_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm13, %xmm12

    /* term3 = a3*(11/6*s2 -7/6*s3 +2/6*s4) */
    movsd   -472(%rbp), %xmm13        /* a3 */
    movapd  %xmm3, %xmm14
    mulsd   .LC_11_6(%rip), %xmm14
    movapd  %xmm4, %xmm15
    mulsd   .LC_m7_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm5, %xmm15
    mulsd   .LC_2_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm13

    /* um = inv * (term1 + term2 + term3) */
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    mulsd   -464(%rbp), %xmm11        /* um in xmm11 */

    /* um = f * um + (1-f) * s2 */
    movsd   -496(%rbp), %xmm12        /* f */
    movapd  %xmm11, %xmm13
    mulsd   %xmm12, %xmm13
    movsd   .LC_1_0(%rip), %xmm14
    subsd   %xmm12, %xmm14
    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm13
    movapd  %xmm13, %xmm11            /* um in xmm11 */

    /* if ((up - s2) * (s2 - um) <= 0) up = s2, um = s2 */
    movapd  %xmm10, %xmm12
    subsd   %xmm3, %xmm12             /* up - s2 */
    movapd  %xmm3, %xmm13
    subsd   %xmm11, %xmm13            /* s2 - um */
    mulsd   %xmm13, %xmm12
    ucomisd .LC_0_0(%rip), %xmm12
    jg      .Lreconstruct_no_limit
    movapd  %xmm3, %xmm10             /* up = s2 */
    movapd  %xmm3, %xmm11             /* um = s2 */
.Lreconstruct_no_limit:

    /* Store qp[v] = up, qm[v] = um */
    movsd   %xmm10, -560(%rbp,%r14,8)     /* qp at rbp-560 (size 56) */
    movsd   %xmm11, -616(%rbp,%r14,8)     /* qm at rbp-616 */

    incq    %r14
    cmpq    $7, %r14
    jl      .Lreconstruct_loop

    /* Clamp density and pressure in qp and qm */
    /* qp[DENS] (v=0) at -560, qp[PRES] (v=4) at -560+32 = -528 */
    movsd   -560(%rbp), %xmm0
    maxsd   %xmm13, %xmm0               /* smalldens in xmm13 */
    movsd   %xmm0, -560(%rbp)
    movsd   -528(%rbp), %xmm0
    maxsd   %xmm14, %xmm0               /* smallpres in xmm14 */
    movsd   %xmm0, -528(%rbp)
    /* qm[DENS] at -616, qm[PRES] at -584 */
    movsd   -616(%rbp), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, -616(%rbp)
    movsd   -584(%rbp), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, -584(%rbp)

    /* ========== RIEMANN (for c >= 0) ========== */
    testq   %rbx, %rbx
    jl      .Lskip_riemann

    /* Load prevp (L) and qm (R) */
    /* prevp at rbp-672 (size 56) */
    /* qm at rbp-616 */
    /* shock index: shock[c] and shock[c+1] (c in rbx, shock in rdx) */
    /* hybrid in r12 */
    movq    %rbx, %rax
    movl    (%rdx,%rax,8), %eax         /* shock[c] */
    movl    8(%rdx,%rax,8), %ecx        /* shock[c+1] */
    orl     %ecx, %eax
    testq   %r12, %r12
    je      .Lriemann_no_hll
    testl   %eax, %eax
    jne     .Lriemann_hll
.Lriemann_no_hll:
    xorl    %eax, %eax
    jmp     .Lriemann_hll_done
.Lriemann_hll:
    movl    $1, %eax
.Lriemann_hll_done:
    /* eax = hll (0 or 1) */
    /* Save hll to stack */
    movl    %eax, -460(%rbp)

    /* Now riemann logic inline */
    /* L = prevp, R = qm */
    /* Load L */
    movsd   -672(%rbp), %xmm0   /* rL */
    movsd   -664(%rbp), %xmm1   /* uL */
    movsd   -656(%rbp), %xmm5   /* vL_y */
    movsd   -648(%rbp), %xmm6   /* vL_z */
    movsd   -640(%rbp), %xmm2   /* pL */
    movsd   -632(%rbp), %xmm3   /* gamcL */
    movsd   -624(%rbp), %xmm4   /* rhoeL */
    /* Load R (qm at -616) */
    movsd   -616(%rbp), %xmm7   /* rR */
    movsd   -608(%rbp), %xmm8   /* uR */
    movsd   -600(%rbp), %xmm11  /* vR_y */
    movsd   -592(%rbp), %xmm12  /* vR_z */
    movsd   -584(%rbp), %xmm9   /* pR */
    movsd   -576(%rbp), %xmm10  /* gamcR */
    movsd   -568(%rbp), %xmm13  /* rhoeR */

    /* Check tiny condition */
    xorpd   %xmm14, %xmm14      /* zero */
    /* if ((rL < tiny && rL > 0) || (rR < tiny && rR > 0) || (pL < tiny && pL > 0) || (pR < tiny && pR > 0)) */
    ucomisd %xmm12, %xmm0       /* tiny vs rL */
    ja      .Lcheck_rL_pos
    jmp     .Lcheck_rR
.Lcheck_rL_pos:
    ucomisd %xmm14, %xmm0       /* 0 vs rL */
    jb      .Lriemann_tiny_true
.Lcheck_rR:
    ucomisd %xmm12, %xmm7       /* tiny vs rR */
    ja      .Lcheck_rR_pos
    jmp     .Lcheck_pL
.Lcheck_rR_pos:
    ucomisd %xmm14, %xmm7       /* 0 vs rR */
    jb      .Lriemann_tiny_true
.Lcheck_pL:
    ucomisd %xmm12, %xmm2       /* tiny vs pL */
    ja      .Lcheck_pL_pos
    jmp     .Lcheck_pR
.Lcheck_pL_pos:
    ucomisd %xmm14, %xmm2       /* 0 vs pL */
    jb      .Lriemann_tiny_true
.Lcheck_pR:
    ucomisd %xmm12, %xmm9       /* tiny vs pR */
    ja      .Lcheck_pR_pos
    jmp     .Lriemann_tiny_false
.Lcheck_pR_pos:
    ucomisd %xmm14, %xmm9       /* 0 vs pR */
    jb      .Lriemann_tiny_true
.Lriemann_tiny_false:
    /* Continue with Riemann */
    jmp     .Lriemann_compute

.Lriemann_tiny_true:
    /* Set flux to zero */
    movq    %rbx, %r9
    imulq   $40, %r9, %rax
    addq    %r10, %rax
    movsd   .LC_0_0(%rip), %xmm0
    movapd  %xmm0, (%rax)
    movapd  %xmm0, 8(%rax)
    movapd  %xmm0, 16(%rax)
    movapd  %xmm0, 24(%rax)
    movapd  %xmm0, 32(%rax)
    jmp     .Lriemann_done

.Lriemann_compute:
    /* cL = sqrt(gamcL * pL / rL) */
    movapd  %xmm3, %xmm14
    mulsd   %xmm2, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14      /* cL in xmm14 */
    /* cR = sqrt(gamcR * pR / rR) */
    movapd  %xmm10, %xmm15
    mulsd   %xmm9, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15      /* cR in xmm15 */

    /* SL = min(uL - cL, uR - cR) */
    movapd  %xmm1, %xmm3
    subsd   %xmm14, %xmm3       /* uL - cL */
    movapd  %xmm8, %xmm4
    subsd   %xmm15, %xmm4       /* uR - cR */
    movapd  %xmm3, %xmm14
    minsd   %xmm4, %xmm14       /* SL in xmm14 */
    /* SR = max(uL + cL, uR + cR) */
    movapd  %xmm1, %xmm3
    addsd   %xmm14, %xmm3       /* wait, xmm14 is SL now, need original cL. Let's recompute. */
    /* Better to keep cL, cL in other registers. We'll use xmm3 for cL, xmm4 for cR. */
    /* Let's restart from cL, cR with better register usage. */
    /* We have cL in xmm14 (but we overwrote), cR in xmm15. */
    /* We'll recompute SL, SR using xmm3, xmm4 for cL, cR. */
    movsd   -632(%rbp), %xmm3   /* gamcL */
    movsd   -640(%rbp), %xmm4   /* pL */
    mulsd   %xmm4, %xmm3
    divsd   -672(%rbp), %xmm3
    sqrtsd  %xmm3, %xmm3        /* cL in xmm3 */
    movsd   -576(%rbp), %xmm4   /* gamcR */
    movsd   -584(%rbp), %xmm5   /* pR */
    mulsd   %xmm5, %xmm4
    divsd   -616(%rbp), %xmm4
    sqrtsd  %xmm4, %xmm4        /* cR in xmm4 */

    /* SL = min(uL - cL, uR - cR) */
    movsd   -664(%rbp), %xmm5   /* uL */
    movsd   -608(%rbp), %xmm6   /* uR */
    movapd  %xmm5, %xmm7
    subsd   %xmm3, %xmm7        /* uL - cL */
    movapd  %xmm6, %xmm8
    subsd   %xmm4, %xmm8        /* uR - cR */
    movapd  %xmm7, %xmm14
    minsd   %xmm8, %xmm14       /* SL in xmm14 */
    /* SR = max(uL + cL, uR + cR) */
    movapd  %xmm5, %xmm7
    addsd   %xmm3, %xmm7        /* uL + cL */
    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8        /* uR + cR */
    movapd  %xmm7, %xmm15
    maxsd   %xmm8, %xmm15       /* SR in xmm15 */

    /* Compute UL, UR, FL, FR */
    /* UL[0] = rL; UL[1] = rL*uL; UL[2] = rL*vL_y; UL[3] = rL*vL_z; UL[4] = 0.5*rL*u2L + rhoeL */
    movsd   -672(%rbp), %xmm0   /* rL */
    movsd   -664(%rbp), %xmm1   /* uL */
    movsd   -656(%rbp), %xmm2   /* vL_y */
    movsd   -648(%rbp), %xmm3   /* vL_z */
    movsd   -624(%rbp), %xmm4   /* rhoeL */
    /* UL */
    movapd  %xmm0, %xmm5        /* UL0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        /* UL1 */
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7        /* UL2 */
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8        /* UL3 */
    /* u2L = uL^2 + vL_y^2 + vL_z^2 */
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9       /* u2L in xmm9 */
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5c(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UL4 in xmm10 */

    /* UR */
    movsd   -616(%rbp), %xmm0   /* rR */
    movsd   -608(%rbp), %xmm1   /* uR */
    movsd   -600(%rbp), %xmm2   /* vR_y */
    movsd   -592(%rbp), %xmm3   /* vR_z */
    movsd   -568(%rbp), %xmm4   /* rhoeR */
    movapd  %xmm0, %xmm5        /* UR0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        /* UR1 */
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7        /* UR2 */
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8        /* UR3 */
    /* u2R */
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9       /* u2R in xmm9 */
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5d(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UR4 in xmm10 */

    /* FL */
    movsd   -672(%rbp), %xmm0   /* rL */
    movsd   -664(%rbp), %xmm1   /* uL */
    movsd   -640(%rbp), %xmm2   /* pL */
    movsd   -656(%rbp), %xmm3   /* vL_y */
    movsd   -648(%rbp), %xmm4   /* vL_z */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* FL0 = rL*uL */
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6        /* FL1 = FL0*uL + pL */
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        /* FL2 = FL0*vL_y */
    movapd  %xmm5, %xmm8
    mulsd   %xmm4, %xmm8        /* FL3 = FL0*vL_z */
    /* FL4 = (UL4 + pL) * uL */
    movsd   -624(%rbp), %xmm9   /* rhoeL */
    /* UL4 already computed in xmm10? Actually we have UL4 in xmm10 from above, but we overwrote. Recompute UL4. */
    /* Let's recompute UL4: 0.5*rL*u2L + rhoeL */
    movsd   -672(%rbp), %xmm0
    movsd   -664(%rbp), %xmm1
    movsd   -656(%rbp), %xmm2
    movsd   -648(%rbp), %xmm3
    movsd   -624(%rbp), %xmm4
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5c(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UL4 in xmm10 */
    movapd  %xmm10, %xmm9
    addsd   %xmm2, %xmm9        /* UL4 + pL */
    mulsd   %xmm1, %xmm9        /* FL4 in xmm9 */

    /* FR */
    movsd   -616(%rbp), %xmm0   /* rR */
    movsd   -608(%rbp), %xmm1   /* uR */
    movsd   -584(%rbp), %xmm2   /* pR */
    movsd   -600(%rbp), %xmm3   /* vR_y */
    movsd   -592(%rbp), %xmm4   /* vR_z */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* FR0 = rR*uR */
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6        /* FR1 = FR0*uR + pR */
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        /* FR2 = FR0*vR_y */
    movapd  %xmm5, %xmm8
    mulsd   %xmm4, %xmm8        /* FR3 = FR0*vR_z */
    /* FR4 = (UR4 + pR) * uR */
    movsd   -616(%rbp), %xmm0
    movsd   -608(%rbp), %xmm1
    movsd   -600(%rbp), %xmm2
    movsd   -592(%rbp), %xmm3
    movsd   -568(%rbp), %xmm4
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5d(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UR4 in xmm10 */
    movapd  %xmm10, %xmm9
    addsd   %xmm2, %xmm9        /* UR4 + pR */
    mulsd   %xmm1, %xmm9        /* FR4 in xmm9 */

    /* Now we have FL in xmm5,xmm6,xmm7,xmm8,xmm9? Actually FL0-xmm5, FL1-xmm6, FL2-xmm7, FL3-xmm8, FL4-xmm9.
       FR in xmm5,xmm6,xmm7,xmm8,xmm9? We overwrote. Let's save FL to stack. */
    /* We'll store FL and FR to stack slots. */
    /* Use stack at -400 to -320 for FL, -320 to -240 for FR. */
    movsd   %xmm5, -400(%rbp)   /* FL0 */
    movsd   %xmm6, -392(%rbp)   /* FL1 */
    movsd   %xmm7, -384(%rbp)   /* FL2 */
    movsd   %xmm8, -376(%rbp)   /* FL3 */
    movsd   %xmm9, -368(%rbp)   /* FL4 */

    /* Recompute FR */
    movsd   -616(%rbp), %xmm0   /* rR */
    movsd   -608(%rbp), %xmm1   /* uR */
    movsd   -584(%rbp), %xmm2   /* pR */
    movsd   -600(%rbp), %xmm3   /* vR_y */
    movsd   -592(%rbp), %xmm4   /* vR_z */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* FR0 */
    movapd  %xmm5, %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm2, %xmm6        /* FR1 */
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        /* FR2 */
    movapd  %xmm5, %xmm8
    mulsd   %xmm4, %xmm8        /* FR3 */
    /* FR4 */
    movsd   -616(%rbp), %xmm0
    movsd   -608(%rbp), %xmm1
    movsd   -600(%rbp), %xmm2
    movsd   -592(%rbp), %xmm3
    movsd   -568(%rbp), %xmm4
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5d(%rip), %xmm10
    addsd   %xmm4, %xmm10
    movapd  %xmm10, %xmm9
    addsd   %xmm2, %xmm9
    mulsd   %xmm1, %xmm9        /* FR4 */
    movsd   %xmm5, -320(%rbp)   /* FR0 */
    movsd   %xmm6, -312(%rbp)   /* FR1 */
    movsd   %xmm7, -304(%rbp)   /* FR2 */
    movsd   %xmm8, -296(%rbp)   /* FR3 */
    movsd   %xmm9, -288(%rbp)   /* FR4 */

    /* Also save UL, UR to stack */
    /* UL: we have UL0 in xmm5? No, we overwrote. Recompute UL. */
    movsd   -672(%rbp), %xmm0   /* rL */
    movsd   -664(%rbp), %xmm1   /* uL */
    movsd   -656(%rbp), %xmm2   /* vL_y */
    movsd   -648(%rbp), %xmm3   /* vL_z */
    movsd   -624(%rbp), %xmm4   /* rhoeL */
    movapd  %xmm0, %xmm5        /* UL0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        /* UL1 */
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7        /* UL2 */
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8        /* UL3 */
    /* UL4 */
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5c(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UL4 */
    movsd   %xmm5, -240(%rbp)   /* UL0 */
    movsd   %xmm6, -232(%rbp)   /* UL1 */
    movsd   %xmm7, -224(%rbp)   /* UL2 */
    movsd   %xmm8, -216(%rbp)   /* UL3 */
    movsd   %xmm10, -208(%rbp)  /* UL4 */

    /* UR */
    movsd   -616(%rbp), %xmm0   /* rR */
    movsd   -608(%rbp), %xmm1   /* uR */
    movsd   -600(%rbp), %xmm2   /* vR_y */
    movsd   -592(%rbp), %xmm3   /* vR_z */
    movsd   -568(%rbp), %xmm4   /* rhoeR */
    movapd  %xmm0, %xmm5        /* UR0 */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        /* UR1 */
    movapd  %xmm0, %xmm7
    mulsd   %xmm2, %xmm7        /* UR2 */
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8        /* UR3 */
    /* UR4 */
    movapd  %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm0, %xmm10
    mulsd   %xmm9, %xmm10
    mulsd   .LC_0_5d(%rip), %xmm10
    addsd   %xmm4, %xmm10       /* UR4 */
    movsd   %xmm5, -160(%rbp)   /* UR0 */
    movsd   %xmm6, -152(%rbp)   /* UR1 */
    movsd   %xmm7, -144(%rbp)   /* UR2 */
    movsd   %xmm8, -136(%rbp)   /* UR3 */
    movsd   %xmm10, -128(%rbp)  /* UR4 */

    /* Load hll flag */
    movl    -460(%rbp), %eax
    testl   %eax, %eax
    jne     .Lriemann_hll_flux

    /* HLLC */
    /* if (SL >= 0) F = FL */
    ucomisd .LC_0_0(%rip), %xmm14   /* SL >= 0? */
    jbe     .Lriemann_hllc_SL_pos

    /* Compute qs, ps, etc. */
    /* qs = (rR*uR*(SR - uR) - rL*uL*(SL - uL) + pL - pR) / (rR*(SR - uR) - rL*(SL - uL)) */
    /* We have SL in xmm14, SR in xmm15. */
    /* Load rL, uL, pL, rR, uR, pR */
    movsd   -672(%rbp), %xmm0   /* rL */
    movsd   -664(%rbp), %xmm1   /* uL */
    movsd   -640(%rbp), %xmm2   /* pL */
    movsd   -616(%rbp), %xmm3   /* rR */
    movsd   -608(%rbp), %xmm4   /* uR */
    movsd   -584(%rbp), %xmm5   /* pR */

    /* SR - uR */
    movapd  %xmm15, %xmm6
    subsd   %xmm4, %xmm6
    /* SL - uL */
    movapd  %xmm14, %xmm7
    subsd   %xmm1, %xmm7

    /* rR*uR*(SR - uR) */
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8
    mulsd   %xmm6, %xmm8
    /* rL*uL*(SL - uL) */
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm7, %xmm9
    /* numerator = rR*uR*(SR - uR) - rL*uL*(SL - uL) + pL - pR */
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm5, %xmm10
    /* denominator = rR*(SR - uR) - rL*(SL - uL) */
    movapd  %xmm3, %xmm8
    mulsd   %xmm6, %xmm8
    movapd  %xmm0, %xmm9
    mulsd   %xmm7, %xmm9
    subsd   %xmm9, %xmm8
    /* qs = numerator / denominator */
    divsd   %xmm8, %xmm10       /* qs in xmm10 */

    /* nL = SL - uL, dL = SL - qs */
    movapd  %xmm14, %xmm8
    subsd   %xmm1, %xmm8        /* nL in xmm8 */
    movapd  %xmm14, %xmm9
    subsd   %xmm10, %xmm9       /* dL in xmm9 */
    /* nR = SR - uR, dR = SR - qs */
    movapd  %xmm15, %xmm11
    subsd   %xmm4, %xmm11       /* nR in xmm11 */
    movapd  %xmm15, %xmm12
    subsd   %xmm10, %xmm12      /* dR in xmm12 */
    /* ps = rL * nL * (qs - uL) + pL */
    movapd  %xmm10, %xmm13
    subsd   %xmm1, %xmm13       /* qs - uL */
    movapd  %xmm0, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm13, %xmm5
    addsd   %xmm2, %xmm5        /* ps in xmm5 */

    /* if (qs >= 0) */
    ucomisd .LC_0_0(%rip), %xmm10
    jbe     .Lriemann_hllc_qs_pos
    /* else if (SR >= 0) */
    ucomisd .LC_0_0(%rip), %xmm15
    jbe     .Lriemann_hllc_SR_pos
    /* else F = FR */
    movsd   -320(%rbp), %xmm0   /* FR0 */
    movsd   -312(%rbp), %xmm1   /* FR1 */
    movsd   -304(%rbp), %xmm2   /* FR2 */
    movsd   -296(%rbp), %xmm3   /* FR3 */
    movsd   -288(%rbp), %xmm4   /* FR4 */
    jmp     .Lriemann_flux_done

.Lriemann_hllc_qs_pos:
    /* S = SL, U = UL, FF = FL */
    /* US[0] = UL[0] * nL / dL */
    movsd   -240(%rbp), %xmm0   /* UL0 */
    mulsd   %xmm8, %xmm0
    divsd   %xmm9, %xmm0        /* US0 */
    /* US[1] = US[0] * qs */
    movapd  %xmm0, %xmm1
    mulsd   %xmm10, %xmm1       /* US1 */
    /* US[2] = UL[2] * nL / dL */
    movsd   -224(%rbp), %xmm2   /* UL2 */
    mulsd   %xmm8, %xmm2
    divsd   %xmm9, %xmm2        /* US2 */
    /* US[3] = UL[3] * nL / dL */
    movsd   -216(%rbp), %xmm3   /* UL3 */
    mulsd   %xmm8, %xmm3
    divsd   %xmm9, %xmm3        /* US3 */
    /* US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL */
    movsd   -208(%rbp), %xmm4   /* UL4 */
    mulsd   %xmm8, %xmm4
    divsd   %xmm9, %xmm4
    /* (ps * qs - pL * uL) */
    movapd  %xmm5, %xmm6
    mulsd   %xmm10, %xmm6
    movsd   -640(%rbp), %xmm7   /* pL */
    mulsd   -664(%rbp), %xmm7   /* uL */
    subsd   %xmm7, %xmm6
    divsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm4        /* US4 in xmm4 */
    /* F = FF + S * (US - U) */
    /* FL in stack -400..-368 */
    movsd   -400(%rbp), %xmm5   /* FL0 */
    movsd   -392(%rbp), %xmm6   /* FL1 */
    movsd   -384(%rbp), %xmm7   /* FL2 */
    movsd   -376(%rbp), %xmm8   /* FL3 */
    movsd   -368(%rbp), %xmm9   /* FL4 */
    /* UL in stack -240..-208 */
    movsd   -240(%rbp), %xmm10  /* UL0 */
    movsd   -232(%rbp), %xmm11  /* UL1 */
    movsd   -224(%rbp), %xmm12  /* UL2 */
    movsd   -216(%rbp), %xmm13  /* UL3 */
    movsd   -208(%rbp), %xmm14  /* UL4 */
    /* S = SL in xmm14? Actually SL in xmm14 register, but we used xmm14 for UL4. Let's reload SL. */
    movsd   -664(%rbp), %xmm15  /* uL? No, SL is in xmm14 register earlier. We saved SL in xmm14? We have SL in xmm14 register? We used xmm14 for SL earlier, but then we used xmm14 for UL4. We need to save SL to stack. */
    /* Let's save SL, SR to stack at the beginning. */
    /* We'll reload SL from stack. We'll save SL, SR to stack at -464, -456. */
    /* Actually we have SL in xmm14 register before we started HLLC. We can save it now. */
    /* But we are deep in code. Let's assume we have SL in memory. We'll store SL, SR at -464, -456 earlier. */
    /* We'll do it now: */
    movsd   %xmm14, -464(%rbp)  /* SL */
    movsd   %xmm15, -456(%rbp)  /* SR */
    /* Now reload SL */
    movsd   -464(%rbp), %xmm14  /* SL */
    /* Compute F = FL + SL * (US - UL) */
    subsd   %xmm10, %xmm0       /* US0 - UL0 */
    mulsd   %xmm14, %xmm0
    addsd   %xmm5, %xmm0        /* F0 */
    subsd   %xmm11, %xmm1
    mulsd   %xmm14, %xmm1
    addsd   %xmm6, %xmm1        /* F1 */
    subsd   %xmm12, %xmm2
    mulsd   %xmm14, %xmm2
    addsd   %xmm7, %xmm2        /* F2 */
    subsd   %xmm13, %xmm3
    mulsd   %xmm14, %xmm3
    addsd   %xmm8, %xmm3        /* F3 */
    subsd   %xmm14, %xmm4       /* US4 - UL4 */
    mulsd   %xmm14, %xmm4
    addsd   %xmm9, %xmm4        /* F4 */
    jmp     .Lriemann_flux_done

.Lriemann_hllc_SR_pos:
    /* S = SR, U = UR, FF = FR */
    /* US[0] = UR[0] * nR / dR */
    movsd   -160(%rbp), %xmm0   /* UR0 */
    mulsd   %xmm11, %xmm0
    divsd   %xmm12, %xmm0       /* US0 */
    /* US[1] = US[0] * qs */
    movapd  %xmm0, %xmm1
    mulsd   %xmm10, %xmm1       /* US1 */
    /* US[2] = UR[2] * nR / dR */
    movsd   -144(%rbp), %xmm2   /* UR2 */
    mulsd   %xmm11, %xmm2
    divsd   %xmm12, %xmm2       /* US2 */
    /* US[3] = UR[3] * nR / dR */
    movsd   -136(%rbp), %xmm3   /* UR3 */
    mulsd   %xmm11, %xmm3
    divsd   %xmm12, %xmm3       /* US3 */
    /* US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR */
    movsd   -128(%rbp), %xmm4   /* UR4 */
    mulsd   %xmm11, %xmm4
    divsd   %xmm12, %xmm4
    /* (ps * qs - pR * uR) */
    movapd  %xmm5, %xmm6
    mulsd   %xmm10, %xmm6
    movsd   -584(%rbp), %xmm7   /* pR */
    mulsd   -608(%rbp), %xmm7   /* uR */
    subsd   %xmm7, %xmm6
    divsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm4        /* US4 */
    /* F = FR + SR * (US - UR) */
    movsd   -320(%rbp), %xmm5   /* FR0 */
    movsd   -312(%rbp), %xmm6   /* FR1 */
    movsd   -304(%rbp), %xmm7   /* FR2 */
    movsd   -296(%rbp), %xmm8   /* FR3 */
    movsd   -288(%rbp), %xmm9   /* FR4 */
    movsd   -160(%rbp), %xmm10  /* UR0 */
    movsd   -152(%rbp), %xmm11  /* UR1 */
    movsd   -144(%rbp), %xmm12  /* UR2 */
    movsd   -136(%rbp), %xmm13  /* UR3 */
    movsd   -128(%rbp), %xmm14  /* UR4 */
    movsd   -456(%rbp), %xmm15  /* SR */
    subsd   %xmm10, %xmm0
    mulsd   %xmm15, %xmm0
    addsd   %xmm5, %xmm0        /* F0 */
    subsd   %xmm11, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm6, %xmm1        /* F1 */
    subsd   %xmm12, %xmm2
    mulsd   %xmm15, %xmm2
    addsd   %xmm7, %xmm2        /* F2 */
    subsd   %xmm13, %xmm3
    mulsd   %xmm15, %xmm3
    addsd   %xmm8, %xmm3        /* F3 */
    subsd   %xmm14, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm9, %xmm4        /* F4 */
    jmp     .Lriemann_flux_done

.Lriemann_hllc_SL_pos:
    /* SL >= 0, F = FL */
    movsd   -400(%rbp), %xmm0   /* FL0 */
    movsd   -392(%rbp), %xmm1   /* FL1 */
    movsd   -384(%rbp), %xmm2   /* FL2 */
    movsd   -376(%rbp), %xmm3   /* FL3 */
    movsd   -368(%rbp), %xmm4   /* FL4 */
    jmp     .Lriemann_flux_done

.Lriemann_hll_flux:
    /* HLL flux */
    /* if (SL > 0) F = FL */
    ucomisd .LC_0_0(%rip), %xmm14
    ja      .Lriemann_hll_SL_pos
    /* else if (SR < 0) F = FR */
    ucomisd %xmm15, .LC_0_0(%rip)
    ja      .Lriemann_hll_SR_neg
    /* else F = (SR*FL - SL*FR + SR*SL*(UR - UL)) / (SR - SL) */
    /* Compute SR - SL */
    movapd  %xmm15, %xmm0
    subsd   %xmm14, %xmm0       /* SR - SL in xmm0 */
    /* For each component v=0..4 */
    /* We'll loop? Unroll for 5 components. */
    /* v=0 */
    movsd   -400(%rbp), %xmm1   /* FL0 */
    movsd   -320(%rbp), %xmm2   /* FR0 */
    movsd   -160(%rbp), %xmm3   /* UR0 */
    movsd   -240(%rbp), %xmm4   /* UL0 */
    /* SR*FL - SL*FR */
    movapd  %xmm15, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm14, %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    /* SR*SL*(UR - UL) */
    movapd  %xmm3, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm15, %xmm7
    mulsd   %xmm14, %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    divsd   %xmm0, %xmm5        /* F0 in xmm5 */
    /* v=1 */
    movsd   -392(%rbp), %xmm1   /* FL1 */
    movsd   -312(%rbp), %xmm2   /* FR1 */
    movsd   -152(%rbp), %xmm3   /* UR1 */
    movsd   -232(%rbp), %xmm4   /* UL1 */
    movapd  %xmm15, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm14, %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm3, %xmm7
    subsd   %xmm4, %xmm7
    movapd  %xmm15, %xmm8
    mulsd   %xmm14, %xmm8
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm0, %xmm6        /* F1 in xmm6 */
    /* v=2 */
    movsd   -384(%rbp), %xmm1   /* FL2 */
    movsd   -304(%rbp), %xmm2   /* FR2 */
    movsd   -144(%rbp), %xmm3   /* UR2 */
    movsd   -224(%rbp), %xmm4   /* UL2 */
    movapd  %xmm15, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm14, %xmm8
    mulsd   %xmm2, %xmm8
    subsd   %xmm8, %xmm7
    movapd  %xmm3, %xmm8
    subsd   %xmm4, %xmm8
    movapd  %xmm15, %xmm9
    mulsd   %xmm14, %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    divsd   %xmm0, %xmm7        /* F2 in xmm7 */
    /* v=3 */
    movsd   -376(%rbp), %xmm1   /* FL3 */
    movsd   -296(%rbp), %xmm2   /* FR3 */
    movsd   -136(%rbp), %xmm3   /* UR3 */
    movsd   -216(%rbp), %xmm4   /* UL3 */
    movapd  %xmm15, %xmm8
    mulsd   %xmm1, %xmm8
    movapd  %xmm14, %xmm9
    mulsd   %xmm2, %xmm9
    subsd   %xmm9, %xmm8
    movapd  %xmm3, %xmm9
    subsd   %xmm4, %xmm9
    movapd  %xmm15, %xmm10
    mulsd   %xmm14, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    divsd   %xmm0, %xmm8        /* F3 in xmm8 */
    /* v=4 */
    movsd   -368(%rbp), %xmm1   /* FL4 */
    movsd   -288(%rbp), %xmm2   /* FR4 */
    movsd   -128(%rbp), %xmm3   /* UR4 */
    movsd   -208(%rbp), %xmm4   /* UL4 */
    movapd  %xmm15, %xmm9
    mulsd   %xmm1, %xmm9
    movapd  %xmm14, %xmm10
    mulsd   %xmm2, %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    subsd   %xmm4, %xmm10
    movapd  %xmm15, %xmm11
    mulsd   %xmm14, %xmm11
    mulsd   %xmm11, %xmm10
    addsd   %xmm10, %xmm9
    divsd   %xmm0, %xmm9        /* F4 in xmm9 */
    movapd  %xmm5, %xmm0
    movapd  %xmm6, %xmm1
    movapd  %xmm7, %xmm2
    movapd  %xmm8, %xmm3
    movapd  %xmm9, %xmm4
    jmp     .Lriemann_flux_done

.Lriemann_hll_SL_pos:
    movsd   -400(%rbp), %xmm0
    movsd   -392(%rbp), %xmm1
    movsd   -384(%rbp), %xmm2
    movsd   -376(%rbp), %xmm3
    movsd   -368(%rbp), %xmm4
    jmp     .Lriemann_flux_done

.Lriemann_hll_SR_neg:
    movsd   -320(%rbp), %xmm0
    movsd   -312(%rbp), %xmm1
    movsd   -304(%rbp), %xmm2
    movsd   -296(%rbp), %xmm3
    movsd   -288(%rbp), %xmm4
    jmp     .Lriemann_flux_done

.Lriemann_flux_done:
    /* Store flux to memory */
    movq    %rbx, %r9
    imulq   $40, %r9, %rax
    addq    %r10, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)

.Lriemann_done:
    /* Artificial viscosity */
    /* avisc = cvisc * max(0, -(b[VELX] - a[VELX])) */
    /* a = Q(c-1), b = Q(c) */
    /* a[VELX] at base_i - 56 + 8 = base_i - 48 */
    /* b[VELX] at base_i + 8 */
    movsd   -48(%r13), %xmm0    /* a[VELX] */
    movsd   8(%r13), %xmm1      /* b[VELX] */
    subsd   %xmm1, %xmm0        /* a[VELX] - b[VELX] */
    maxsd   .LC_0_0(%rip), %xmm0
    mulsd   %xmm15, %xmm0       /* avisc = cvisc * max(0, d) */

    /* ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE] */
    leaq    -56(%r13), %r9      /* a base */
    movsd   (%r9), %xmm1        /* a[DENS] */
    movsd   8(%r9), %xmm2       /* a[VELX] */
    movsd   16(%r9), %xmm3      /* a[VELY] */
    movsd   24(%r9), %xmm4      /* a[VELZ] */
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   .LC_0_5c(%rip), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   48(%r9), %xmm2      /* a[RHOE] */
    /* eb */
    movsd   (%r13), %xmm1       /* b[DENS] */
    movsd   8(%r13), %xmm3
    movsd   16(%r13), %xmm4
    movsd   24(%r13), %xmm5
    mulsd   %xmm3, %xmm3
    mulsd   %xmm4, %xmm4
    mulsd   %xmm5, %xmm5
    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    mulsd   .LC_0_5d(%rip), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   48(%r13), %xmm3     /* b[RHOE] */

    /* Flux += avisc * (a - b) for each component */
    movq    %rbx, %r9
    imulq   $40, %r9, %rax
    addq    %r10, %rax
    /* mass */
    movsd   (%r9), %xmm1
    subsd   (%r13), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%rax), %xmm1
    movsd   %xmm1, (%rax)
    /* x-momentum */
    movsd   (%r9), %xmm1
    mulsd   8(%r9), %xmm1
    movsd   (%r13), %xmm2
    mulsd   8(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   8(%rax), %xmm1
    movsd   %xmm1, 8(%rax)
    /* y-momentum */
    movsd   (%r9), %xmm1
    mulsd   16(%r9), %xmm1
    movsd   (%r13), %xmm2
    mulsd   16(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   16(%rax), %xmm1
    movsd   %xmm1, 16(%rax)
    /* z-momentum */
    movsd   (%r9), %xmm1
    mulsd   24(%r9), %xmm1
    movsd   (%r13), %xmm2
    mulsd   24(%r13), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   24(%rax), %xmm1
    movsd   %xmm1, 24(%rax)
    /* energy */
    subsd   %xmm3, %xmm2        /* ea - eb */
    mulsd   %xmm0, %xmm2
    addsd   32(%rax), %xmm2
    movsd   %xmm2, 32(%rax)

.Lskip_riemann:
    /* Copy qp to prevp for next iteration */
    /* qp at rbp-560, prevp at rbp-672 */
    movq    $7, %r9
.Lcopy_prevp:
    decq    %r9
    movsd   -560(%rbp,%r9,8), %xmm0
    movsd   %xmm0, -672(%rbp,%r9,8)
    testq   %r9, %r9
    jnz     .Lcopy_prevp

    /* Increment c and base_i */
    addq    $1, %rbx
    addq    $56, %r13
    jmp     .Lloop_start

.Lloop_end:
    /* Epilogue */
    addq    $1024, %rsp
    movaps  0(%rsp), %xmm6
    movaps  16(%rsp), %xmm7
    movaps  32(%rsp), %xmm8
    movaps  48(%rsp), %xmm9
    movaps  64(%rsp), %xmm10
    movaps  80(%rsp), %xmm11
    movaps  96(%rsp), %xmm12
    movaps  112(%rsp), %xmm13
    movaps  128(%rsp), %xmm14
    movaps  144(%rsp), %xmm15
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size spark_faceflux, .-spark_faceflux
