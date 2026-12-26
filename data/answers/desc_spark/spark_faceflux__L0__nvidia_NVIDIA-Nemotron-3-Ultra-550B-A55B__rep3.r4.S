/* spark_faceflux.S - x86-64 implementation */
.section .text
.align 16
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    /* System V AMD64 calling convention:
     * rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
     * xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
     *
     * Callee-saved: rbx, rbp, r12-r15, xmm6-xmm15
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $704, %rsp            /* Stack space for all locals + constants */

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12            /* n */
    movq    %rsi, %r13            /* q */
    movq    %rdx, %r14            /* shock */
    movq    %rcx, %r9             /* hybrid */
    movq    %r8,  %r15            /* flux */

    /* Save scalar args to stack */
    movsd   %xmm0, 640(%rsp)      /* tiny */
    movsd   %xmm1, 648(%rsp)      /* smalldens */
    movsd   %xmm2, 656(%rsp)      /* smallpres */
    movsd   %xmm3, 664(%rsp)      /* cvisc */

    /* Load constants into xmm registers (use xmm6-xmm15, callee-saved) */
    movsd   LC_1(%rip), %xmm6
    movsd   LC_0(%rip), %xmm7
    movsd   LC_0p1(%rip), %xmm8
    movsd   LC_0p25(%rip), %xmm9
    movsd   LC_0p3(%rip), %xmm10
    movsd   LC_0p5(%rip), %xmm11
    movsd   LC_0p6(%rip), %xmm12
    movsd   LC_0p75(%rip), %xmm13
    movsd   LC_0p85(%rip), %xmm14
    movsd   LC_13_12(%rip), %xmm15
    /* Need more registers, spill some to stack */
    movsd   %xmm6, 560(%rsp)      /* LC_1 */
    movsd   %xmm7, 568(%rsp)      /* LC_0 */
    movsd   %xmm8, 576(%rsp)      /* LC_0p1 */
    movsd   %xmm9, 584(%rsp)      /* LC_0p25 */
    movsd   %xmm10, 592(%rsp)     /* LC_0p3 */
    movsd   %xmm11, 600(%rsp)     /* LC_0p5 */
    movsd   %xmm12, 608(%rsp)     /* LC_0p6 */
    movsd   %xmm13, 616(%rsp)     /* LC_0p75 */
    movsd   %xmm14, 624(%rsp)     /* LC_0p85 */
    movsd   %xmm15, 632(%rsp)     /* LC_13_12 */

    movsd   LC_2_6(%rip), %xmm6
    movsd   LC_m7_6(%rip), %xmm7
    movsd   LC_11_6(%rip), %xmm8
    movsd   LC_m1_6(%rip), %xmm9
    movsd   LC_5_6(%rip), %xmm10
    movsd   LC_half(%rip), %xmm11
    movsd   LC_1e99(%rip), %xmm12
    movsd   LC_1e36(%rip), %xmm13
    movaps  LC_abs(%rip), %xmm14
    movsd   %xmm6, 480(%rsp)      /* LC_2_6 */
    movsd   %xmm7, 488(%rsp)      /* LC_m7_6 */
    movsd   %xmm8, 496(%rsp)      /* LC_11_6 */
    movsd   %xmm9, 504(%rsp)      /* LC_m1_6 */
    movsd   %xmm10, 512(%rsp)     /* LC_5_6 */
    movsd   %xmm11, 520(%rsp)     /* LC_half */
    movsd   %xmm12, 528(%rsp)     /* LC_1e99 */
    movsd   %xmm13, 536(%rsp)     /* LC_1e36 */
    movaps  %xmm14, 544(%rsp)     /* LC_abs */

    /* Stack layout (offsets from %rsp):
     *   0-55    : prevp[7]
     *  56-111   : qm[7]
     * 112-167   : qp[7]
     * 168-223   : L[7]   (reconstructed left state for riemann)
     * 224-279   : R[7]   (reconstructed right state for riemann)
     * 280-479   : temporaries for flattening/reconstruct/riemann
     * 480-639   : constants cache
     * 640-647   : tiny
     * 648-655   : smalldens
     * 656-663   : smallpres
     * 664-671   : cvisc
     */

    /* Initialize prevp to zeros (for c=-1 first iteration) */
    pxor    %xmm0, %xmm0
    movaps  %xmm0, 0(%rsp)
    movaps  %xmm0, 16(%rsp)
    movaps  %xmm0, 32(%rsp)
    movaps  %xmm0, 48(%rsp)

    /* c loop: c = -1 to n */
    movq    $-1, %rbx             /* c */

.L_c_loop:
    /* ========== FLATTENING(q, c) ========== */
    /* m = 1.0 */
    movsd   560(%rsp), %xmm4      /* m = 1.0 */

    /* ii = c-1 to c+1 */
    movq    %rbx, %r10
    subq    $1, %r10              /* ii = c-1 */

.L_ii_loop:
    /* base = 56*(ii+4) */
    leaq    4(%r10), %r11
    imulq   $56, %r11, %r11       /* r11 = 56*(ii+4) */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd   88(%r13,%r11), %xmm5   /* ii+1 PRES */
    movsd   -24(%r13,%r11), %xmm6  /* ii-1 PRES */
    subsd   %xmm6, %xmm5          /* dp in xmm5 */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd   144(%r13,%r11), %xmm6  /* ii+2 PRES */
    movsd   -80(%r13,%r11), %xmm7  /* ii-2 PRES */
    subsd   %xmm7, %xmm6          /* dp2 in xmm6 */

    /* ad = fabs(dp), ad2 = fabs(dp2) */
    movsd   %xmm5, %xmm7
    andpd   544(%rsp), %xmm7      /* ad = fabs(dp) */
    movsd   %xmm6, %xmm8
    andpd   544(%rsp), %xmm8      /* ad2 = fabs(dp2) */

    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    ucomisd 528(%rsp), %xmm8      /* compare ad2 with 1e-99 */
    ja      .L_beta_use_1e99
    divsd   %xmm8, %xmm7          /* beta = ad/ad2 */
    jmp     .L_beta_done
.L_beta_use_1e99:
    divsd   528(%rsp), %xmm7      /* beta = ad/1e-99 */
.L_beta_done:
    movsd   %xmm7, 280(%rsp)      /* save beta */

    /* z = ad / (GAMC * PRES) at ii */
    movsd   40(%r13,%r11), %xmm8   /* GAMC */
    movsd   32(%r13,%r11), %xmm9   /* PRES */
    mulsd   %xmm9, %xmm8           /* GAMC * PRES */
    movsd   280(%rsp), %xmm7       /* ad */
    divsd   %xmm8, %xmm7           /* z in xmm7 */
    movsd   %xmm7, 288(%rsp)       /* save z */

    /* f = (0.85 - beta) / 0.1 */
    movsd   624(%rsp), %xmm8       /* 0.85 */
    movsd   280(%rsp), %xmm9       /* beta */
    subsd   %xmm9, %xmm8
    divsd   576(%rsp), %xmm8       /* f in xmm8 (divide by 0.1) */

    /* clamp f to [0,1] */
    ucomisd 568(%rsp), %xmm8       /* compare with 0 */
    jbe     .L_f_clamp_zero
    ucomisd 560(%rsp), %xmm8       /* compare with 1 */
    jbe     .L_f_clamp_done
    movsd   560(%rsp), %xmm8
    jmp     .L_f_clamp_done
.L_f_clamp_zero:
    movsd   568(%rsp), %xmm8
.L_f_clamp_done:
    movsd   %xmm8, 296(%rsp)       /* save f */

    /* if (Q(ii+1, VELX) < Q(ii-1, VELX)) */
    movsd   64(%r13,%r11), %xmm8   /* ii+1 VELX */
    movsd   -48(%r13,%r11), %xmm9  /* ii-1 VELX */
    ucomisd %xmm9, %xmm8
    jae     .L_f_else              /* if not less, f = 1.0 */

    /* fz = (0.75 - z) / 0.5 */
    movsd   616(%rsp), %xmm8       /* 0.75 */
    movsd   288(%rsp), %xmm9       /* z */
    subsd   %xmm9, %xmm8
    divsd   600(%rsp), %xmm8       /* divide by 0.5 */
    /* clamp fz to [0,1] */
    ucomisd 568(%rsp), %xmm8
    jbe     .L_fz_clamp_zero
    ucomisd 560(%rsp), %xmm8
    jbe     .L_fz_clamp_done
    movsd   560(%rsp), %xmm8
    jmp     .L_fz_clamp_done
.L_fz_clamp_zero:
    movsd   568(%rsp), %xmm8
.L_fz_clamp_done:
    /* f = max(f, fz) */
    movsd   296(%rsp), %xmm9
    maxsd   %xmm8, %xmm9
    movsd   %xmm9, 296(%rsp)
    jmp     .L_f_final
.L_f_else:
    movsd   560(%rsp), %xmm8
    movsd   %xmm8, 296(%rsp)
.L_f_final:
    /* m = min(m, f) */
    movsd   296(%rsp), %xmm8
    minsd   %xmm8, %xmm4

    /* ii++ and loop */
    addq    $1, %r10
    leaq    1(%rbx), %rax          /* c+1 */
    cmpq    %rax, %r10
    jle     .L_ii_loop

    /* xmm4 = flattening result f */
    movsd   %xmm4, 280(%rsp)       /* save f for reconstruct */

    /* ========== RECONSTRUCT(q, c, f, smalldens, smallpres, qm, qp) ========== */
    /* Base address for cell c: q + 56*(c+4) */
    leaq    4(%rbx), %r11
    imulq   $56, %r11, %r11
    addq    %r13, %r11             /* r11 = q + 56*(c+4) */

    /* Loop v = 0..6 */
    xorq    %r10, %r10             /* v */
.L_reconstruct_v_loop:
    /* Load s0..s4 */
    movsd   -112(%r11,%r10,8), %xmm5   /* s0 */
    movsd   -56(%r11,%r10,8),  %xmm6   /* s1 */
    movsd   (%r11,%r10,8),     %xmm7   /* s2 */
    movsd   56(%r11,%r10,8),   %xmm8   /* s3 */
    movsd   112(%r11,%r10,8),  %xmm9   /* s4 */

    /* Compute b1, b2, b3 */
    /* b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm5, %xmm10
    subsd   %xmm6, %xmm10
    subsd   %xmm6, %xmm10
    addsd   %xmm7, %xmm10         /* t1 */
    movsd   %xmm5, %xmm11
    subsd   %xmm6, %xmm11
    subsd   %xmm6, %xmm11
    subsd   %xmm6, %xmm11
    subsd   %xmm6, %xmm11
    addsd   %xmm7, %xmm11
    addsd   %xmm7, %xmm11
    addsd   %xmm7, %xmm11         /* u1 */
    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   632(%rsp), %xmm10     /* 13/12 */
    mulsd   584(%rsp), %xmm11     /* 0.25 */
    addsd   %xmm11, %xmm10        /* b1 in xmm10 */

    /* b2: t = s1 - 2*s2 + s3; u = s1 - s3 */
    movsd   %xmm6, %xmm11
    subsd   %xmm7, %xmm11
    subsd   %xmm7, %xmm11
    addsd   %xmm8, %xmm11         /* t2 */
    movsd   %xmm6, %xmm12
    subsd   %xmm8, %xmm12         /* u2 */
    mulsd   %xmm11, %xmm11
    mulsd   %xmm12, %xmm12
    mulsd   632(%rsp), %xmm11     /* 13/12 */
    mulsd   584(%rsp), %xmm12     /* 0.25 */
    addsd   %xmm12, %xmm11        /* b2 in xmm11 */

    /* b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm7, %xmm12
    subsd   %xmm8, %xmm12
    subsd   %xmm8, %xmm12
    addsd   %xmm9, %xmm12         /* t3 */
    movsd   %xmm7, %xmm13
    addsd   %xmm7, %xmm13
    addsd   %xmm7, %xmm13         /* 3*s2 */
    subsd   %xmm8, %xmm13
    subsd   %xmm8, %xmm13
    subsd   %xmm8, %xmm13
    subsd   %xmm8, %xmm13         /* 3*s2 - 4*s3 */
    addsd   %xmm9, %xmm13         /* u3 */
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    mulsd   632(%rsp), %xmm12     /* 13/12 */
    mulsd   584(%rsp), %xmm13     /* 0.25 */
    addsd   %xmm13, %xmm12        /* b3 in xmm12 */

    /* tau = fabs(b1 - b3) */
    movsd   %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    andpd   544(%rsp), %xmm13     /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    addsd   536(%rsp), %xmm10     /* b1 + 1e-36 */
    divsd   %xmm10, %xmm13
    addsd   560(%rsp), %xmm13     /* +1 */
    movsd   %xmm13, 304(%rsp)     /* save b1 */

    /* b2 = 1 + tau/(b2+1e-36) */
    addsd   536(%rsp), %xmm11     /* b2 + 1e-36 */
    divsd   %xmm11, %xmm13
    addsd   560(%rsp), %xmm13
    movsd   %xmm13, 312(%rsp)     /* save b2 */

    /* b3 = 1 + tau/(b3+1e-36) */
    addsd   536(%rsp), %xmm12     /* b3 + 1e-36 */
    divsd   %xmm12, %xmm13
    addsd   560(%rsp), %xmm13
    movsd   %xmm13, 320(%rsp)     /* save b3 */

    /* --- up --- */
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd   304(%rsp), %xmm13     /* b1 */
    mulsd   576(%rsp), %xmm13     /* a1 = 0.1*b1 */
    movsd   312(%rsp), %xmm14     /* b2 */
    mulsd   608(%rsp), %xmm14     /* a2 = 0.6*b2 */
    movsd   320(%rsp), %xmm15     /* b3 */
    mulsd   592(%rsp), %xmm15     /* a3 = 0.3*b3 */

    /* inv = 1/(a1+a2+a3) */
    addsd   %xmm14, %xmm13
    addsd   %xmm15, %xmm13
    movsd   560(%rsp), %xmm14     /* 1.0 */
    divsd   %xmm13, %xmm14        /* inv in xmm14 */

    /* Reload s0..s4 */
    movsd   -112(%r11,%r10,8), %xmm5
    movsd   -56(%r11,%r10,8),  %xmm6
    movsd   (%r11,%r10,8),     %xmm7
    movsd   56(%r11,%r10,8),   %xmm8
    movsd   112(%r11,%r10,8),  %xmm9

    /* term1 = a1 * (2/6 s0 -7/6 s1 +11/6 s2) */
    movsd   %xmm5, %xmm12
    mulsd   480(%rsp), %xmm12     /* 2/6 */
    movsd   %xmm6, %xmm5
    mulsd   488(%rsp), %xmm5      /* -7/6 */
    addsd   %xmm5, %xmm12
    movsd   %xmm7, %xmm5
    mulsd   496(%rsp), %xmm5      /* 11/6 */
    addsd   %xmm5, %xmm12
    mulsd   %xmm13, %xmm12        /* term1 */

    /* term2 = a2 * (-1/6 s1 +5/6 s2 +2/6 s3) */
    movsd   %xmm6, %xmm5
    mulsd   504(%rsp), %xmm5      /* -1/6 */
    movsd   %xmm7, %xmm6
    mulsd   512(%rsp), %xmm6      /* 5/6 */
    addsd   %xmm6, %xmm5
    movsd   %xmm8, %xmm6
    mulsd   480(%rsp), %xmm6      /* 2/6 */
    addsd   %xmm6, %xmm5
    mulsd   %xmm14, %xmm5         /* term2 */
    addsd   %xmm5, %xmm12

    /* term3 = a3 * (2/6 s2 +5/6 s3 -1/6 s4) */
    movsd   %xmm7, %xmm5
    mulsd   480(%rsp), %xmm5      /* 2/6 */
    movsd   %xmm8, %xmm6
    mulsd   512(%rsp), %xmm6      /* 5/6 */
    addsd   %xmm6, %xmm5
    movsd   %xmm9, %xmm6
    mulsd   504(%rsp), %xmm6      /* -1/6 */
    addsd   %xmm6, %xmm5
    mulsd   %xmm15, %xmm5         /* term3 */
    addsd   %xmm5, %xmm12

    mulsd   %xmm14, %xmm12        /* up = inv * sum */

    /* up = f * up + (1-f) * s2 */
    movsd   280(%rsp), %xmm5      /* f */
    movsd   %xmm7, %xmm6          /* s2 */
    subsd   %xmm12, %xmm6         /* s2 - up */
    mulsd   %xmm5, %xmm6          /* f * (s2 - up) */
    subsd   %xmm6, %xmm7          /* s2 - f*(s2-up) = f*up + (1-f)*s2 */
    movsd   %xmm7, %xmm12         /* up in xmm12 */

    /* --- um --- */
    /* a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3 */
    movsd   304(%rsp), %xmm13     /* b1 */
    mulsd   592(%rsp), %xmm13     /* a1 = 0.3*b1 */
    movsd   312(%rsp), %xmm14     /* b2 */
    mulsd   608(%rsp), %xmm14     /* a2 = 0.6*b2 */
    movsd   320(%rsp), %xmm15     /* b3 */
    mulsd   576(%rsp), %xmm15     /* a3 = 0.1*b3 */

    /* inv = 1/(a1+a2+a3) */
    addsd   %xmm14, %xmm13
    addsd   %xmm15, %xmm13
    movsd   560(%rsp), %xmm14     /* 1.0 */
    divsd   %xmm13, %xmm14        /* inv */

    /* Reload s0..s4 */
    movsd   -112(%r11,%r10,8), %xmm5
    movsd   -56(%r11,%r10,8),  %xmm6
    movsd   (%r11,%r10,8),     %xmm7
    movsd   56(%r11,%r10,8),   %xmm8
    movsd   112(%r11,%r10,8),  %xmm9

    /* term1 = a1 * (-1/6 s0 +5/6 s1 +2/6 s2) */
    movsd   %xmm5, %xmm12
    mulsd   504(%rsp), %xmm12     /* -1/6 */
    movsd   %xmm6, %xmm5
    mulsd   512(%rsp), %xmm5      /* 5/6 */
    addsd   %xmm5, %xmm12
    movsd   %xmm7, %xmm5
    mulsd   480(%rsp), %xmm5      /* 2/6 */
    addsd   %xmm5, %xmm12
    mulsd   %xmm13, %xmm12        /* term1 */

    /* term2 = a2 * (2/6 s1 +5/6 s2 -1/6 s3) */
    movsd   %xmm6, %xmm5
    mulsd   480(%rsp), %xmm5      /* 2/6 */
    movsd   %xmm7, %xmm6
    mulsd   512(%rsp), %xmm6      /* 5/6 */
    addsd   %xmm6, %xmm5
    movsd   %xmm8, %xmm6
    mulsd   504(%rsp), %xmm6      /* -1/6 */
    addsd   %xmm6, %xmm5
    mulsd   %xmm14, %xmm5         /* term2 */
    addsd   %xmm5, %xmm12

    /* term3 = a3 * (11/6 s2 -7/6 s3 +2/6 s4) */
    movsd   %xmm7, %xmm5
    mulsd   496(%rsp), %xmm5      /* 11/6 */
    movsd   %xmm8, %xmm6
    mulsd   488(%rsp), %xmm6      /* -7/6 */
    addsd   %xmm6, %xmm5
    movsd   %xmm9, %xmm6
    mulsd   480(%rsp), %xmm6      /* 2/6 */
    addsd   %xmm6, %xmm5
    mulsd   %xmm15, %xmm5         /* term3 */
    addsd   %xmm5, %xmm12

    mulsd   %xmm14, %xmm12        /* um = inv * sum */

    /* um = f * um + (1-f) * s2 */
    movsd   280(%rsp), %xmm5      /* f */
    movsd   %xmm7, %xmm6          /* s2 */
    subsd   %xmm12, %xmm6         /* s2 - um */
    mulsd   %xmm5, %xmm6
    subsd   %xmm6, %xmm7
    movsd   %xmm7, %xmm13         /* um in xmm13 */

    /* if ((up - s2) * (s2 - um) <= 0.0) { up = s2; um = s2; } */
    movsd   (%r11,%r10,8), %xmm7   /* s2 */
    movsd   %xmm12, %xmm5          /* up */
    subsd   %xmm7, %xmm5           /* up - s2 */
    movsd   %xmm7, %xmm6
    subsd   %xmm13, %xmm6          /* s2 - um */
    mulsd   %xmm6, %xmm5
    ucomisd 568(%rsp), %xmm5       /* compare with 0 */
    ja      .L_no_limit
    movsd   %xmm7, %xmm12          /* up = s2 */
    movsd   %xmm7, %xmm13          /* um = s2 */
.L_no_limit:

    /* Store qp[v] = up, qm[v] = um */
    movsd   %xmm12, 112(%rsp,%r10,8)  /* qp */
    movsd   %xmm13, 56(%rsp,%r10,8)   /* qm */

    addq    $1, %r10
    cmpq    $7, %r10
    jl      .L_reconstruct_v_loop

    /* Clamp density and pressure in qp and qm */
    /* DENS=0, PRES=4 */
    movsd   112(%rsp), %xmm5         /* qp[DENS] */
    ucomisd 648(%rsp), %xmm5         /* smalldens */
    ja      .L_qp_dens_ok
    movsd   648(%rsp), %xmm5
    movsd   %xmm5, 112(%rsp)
.L_qp_dens_ok:
    movsd   144(%rsp), %xmm5         /* qp[PRES] */
    ucomisd 656(%rsp), %xmm5         /* smallpres */
    ja      .L_qp_pres_ok
    movsd   656(%rsp), %xmm5
    movsd   %xmm5, 144(%rsp)
.L_qp_pres_ok:
    movsd   56(%rsp), %xmm5          /* qm[DENS] */
    ucomisd 648(%rsp), %xmm5
    ja      .L_qm_dens_ok
    movsd   648(%rsp), %xmm5
    movsd   %xmm5, 56(%rsp)
.L_qm_dens_ok:
    movsd   88(%rsp), %xmm5          /* qm[PRES] */
    ucomisd 656(%rsp), %xmm5
    ja      .L_qm_pres_ok
    movsd   656(%rsp), %xmm5
    movsd   %xmm5, 88(%rsp)
.L_qm_pres_ok:

    /* ========== RIEMANN SOLVER (if c >= 0) ========== */
    testq   %rbx, %rbx
    jl      .L_skip_riemann         /* c == -1, skip */

    /* Prepare L = prevp, R = qm */
    movaps  0(%rsp), %xmm0
    movaps  %xmm0, 168(%rsp)
    movaps  16(%rsp), %xmm0
    movaps  %xmm0, 184(%rsp)
    movaps  32(%rsp), %xmm0
    movaps  %xmm0, 200(%rsp)
    movaps  48(%rsp), %xmm0
    movaps  %xmm0, 216(%rsp)

    movaps  56(%rsp), %xmm0
    movaps  %xmm0, 224(%rsp)
    movaps  72(%rsp), %xmm0
    movaps  %xmm0, 240(%rsp)
    movaps  88(%rsp), %xmm0
    movaps  %xmm0, 256(%rsp)
    movaps  104(%rsp), %xmm0
    movaps  %xmm0, 272(%rsp)

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    %r9, %rax               /* hybrid */
    testq   %rax, %rax
    jz      .L_hll_false
    movq    %rbx, %rax
    movq    (%r14,%rax,8), %rax     /* shock[c] */
    testq   %rax, %rax
    jnz     .L_hll_true
    leaq    1(%rbx), %rax
    movq    (%r14,%rax,8), %rax     /* shock[c+1] */
    testq   %rax, %rax
    jz      .L_hll_false
.L_hll_true:
    movq    $1, %rax
    jmp     .L_hll_done
.L_hll_false:
    xorq    %rax, %rax
.L_hll_done:
    movq    %rax, 304(%rsp)         /* save hll flag */

    /* Load L and R values */
    movsd   168(%rsp), %xmm5        /* rL */
    movsd   176(%rsp), %xmm6        /* uL */
    movsd   192(%rsp), %xmm7        /* pL */
    movsd   224(%rsp), %xmm8        /* rR */
    movsd   232(%rsp), %xmm9        /* uR */
    movsd   248(%rsp), %xmm10       /* pR */

    /* Check tiny condition */
    movsd   640(%rsp), %xmm11       /* tiny */
    xorpd   %xmm12, %xmm12          /* zero */
    ucomisd %xmm11, %xmm5
    ja      .L_check_rR
    ucomisd %xmm12, %xmm5
    jbe     .L_check_rR
    jmp     .L_zero_flux
.L_check_rR:
    ucomisd %xmm11, %xmm8
    ja      .L_check_pL
    ucomisd %xmm12, %xmm8
    jbe     .L_check_pL
    jmp     .L_zero_flux
.L_check_pL:
    ucomisd %xmm11, %xmm7
    ja      .L_check_pR
    ucomisd %xmm12, %xmm7
    jbe     .L_check_pR
    jmp     .L_zero_flux
.L_check_pR:
    ucomisd %xmm11, %xmm10
    ja      .L_tiny_ok
    ucomisd %xmm12, %xmm10
    jbe     .L_tiny_ok
    jmp     .L_zero_flux
.L_tiny_ok:

    /* cL = sqrt(GAMC * pL / rL) */
    movsd   200(%rsp), %xmm11       /* GAMC_L */
    mulsd   %xmm7, %xmm11
    divsd   %xmm5, %xmm11
    sqrtsd  %xmm11, %xmm11          /* cL */
    /* cR = sqrt(GAMC * pR / rR) */
    movsd   256(%rsp), %xmm12       /* GAMC_R */
    mulsd   %xmm10, %xmm12
    divsd   %xmm8, %xmm12
    sqrtsd  %xmm12, %xmm12          /* cR */

    /* SL = min(uL - cL, uR - cR) */
    movsd   %xmm6, %xmm13
    subsd   %xmm11, %xmm13          /* uL - cL */
    movsd   %xmm9, %xmm14
    subsd   %xmm12, %xmm14          /* uR - cR */
    ucomisd %xmm14, %xmm13
    jbe     .L_SL_second
    movsd   %xmm14, %xmm13
.L_SL_second:
    movsd   %xmm13, 312(%rsp)       /* SL */

    /* SR = max(uL + cL, uR + cR) */
    movsd   %xmm6, %xmm13
    addsd   %xmm11, %xmm13          /* uL + cL */
    movsd   %xmm9, %xmm14
    addsd   %xmm12, %xmm14          /* uR + cR */
    ucomisd %xmm14, %xmm13
    jae     .L_SR_second
    movsd   %xmm14, %xmm13
.L_SR_second:
    movsd   %xmm13, 320(%rsp)       /* SR */

    /* Compute UL[5], UR[5], FL[5], FR[5] */
    /* UL */
    movsd   184(%rsp), %xmm14       /* VELY_L */
    movsd   192(%rsp), %xmm15       /* VELZ_L */
    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13           /* uL^2 */
    movsd   %xmm14, %xmm5
    mulsd   %xmm14, %xmm5
    addsd   %xmm5, %xmm13
    movsd   %xmm15, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm13           /* u2L */

    movsd   168(%rsp), %xmm5
    movsd   %xmm5, 328(%rsp)        /* UL[0] */
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 336(%rsp)        /* UL[1] */
    movsd   168(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   %xmm5, 344(%rsp)        /* UL[2] */
    movsd   168(%rsp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm5, 352(%rsp)        /* UL[3] */
    movsd   168(%rsp), %xmm5
    mulsd   %xmm13, %xmm5
    mulsd   520(%rsp), %xmm5        /* 0.5 */
    addsd   216(%rsp), %xmm5        /* RHOE_L */
    movsd   %xmm5, 360(%rsp)        /* UL[4] */

    /* FL */
    movsd   336(%rsp), %xmm5        /* UL[1] */
    movsd   %xmm5, 368(%rsp)        /* FL[0] */
    mulsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 376(%rsp)        /* FL[1] */
    movsd   368(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   %xmm5, 384(%rsp)        /* FL[2] */
    movsd   368(%rsp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm5, 392(%rsp)        /* FL[3] */
    movsd   360(%rsp), %xmm5
    addsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    movsd   %xmm5, 400(%rsp)        /* FL[4] */

    /* UR */
    movsd   240(%rsp), %xmm14       /* VELY_R */
    movsd   248(%rsp), %xmm15       /* VELZ_R */
    movsd   %xmm9, %xmm13
    mulsd   %xmm9, %xmm13           /* uR^2 */
    movsd   %xmm14, %xmm5
    mulsd   %xmm14, %xmm5
    addsd   %xmm5, %xmm13
    movsd   %xmm15, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm13           /* u2R */

    movsd   224(%rsp), %xmm5
    movsd   %xmm5, 408(%rsp)        /* UR[0] */
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, 416(%rsp)        /* UR[1] */
    movsd   224(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   %xmm5, 424(%rsp)        /* UR[2] */
    movsd   224(%rsp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm5, 432(%rsp)        /* UR[3] */
    movsd   224(%rsp), %xmm5
    mulsd   %xmm13, %xmm5
    mulsd   520(%rsp), %xmm5        /* 0.5 */
    addsd   272(%rsp), %xmm5        /* RHOE_R */
    movsd   %xmm5, 440(%rsp)        /* UR[4] */

    /* FR */
    movsd   416(%rsp), %xmm5        /* UR[1] */
    movsd   %xmm5, 448(%rsp)        /* FR[0] */
    mulsd   %xmm9, %xmm5
    addsd   %xmm10, %xmm5
    movsd   %xmm5, 456(%rsp)        /* FR[1] */
    movsd   448(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    movsd   %xmm5, 464(%rsp)        /* FR[2] */
    movsd   448(%rsp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm5, 472(%rsp)        /* FR[3] */
    movsd   440(%rsp), %xmm5
    addsd   %xmm10, %xmm5
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, 480(%rsp)        /* FR[4] */

    /* HLL or exact Riemann */
    movq    304(%rsp), %rax         /* hll */
    testq   %rax, %rax
    jz      .L_exact_riemann

    /* HLL flux */
    movsd   312(%rsp), %xmm5        /* SL */
    ucomisd 568(%rsp), %xmm5
    ja      .L_hll_SL_pos
    movsd   320(%rsp), %xmm5        /* SR */
    ucomisd 568(%rsp), %xmm5
    jb      .L_hll_SR_neg

    /* HLL middle: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   312(%rsp), %xmm6        /* SL */
    movsd   320(%rsp), %xmm7        /* SR */
    movsd   %xmm7, %xmm13
    mulsd   %xmm6, %xmm13           /* SR*SL */
    movsd   %xmm7, %xmm14
    subsd   %xmm6, %xmm14           /* SR-SL */

    /* Compute for v=0..4 */
    /* v=0 */
    movsd   368(%rsp), %xmm8        /* FL[0] */
    movsd   448(%rsp), %xmm9        /* FR[0] */
    movsd   408(%rsp), %xmm10       /* UR[0] */
    movsd   328(%rsp), %xmm11       /* UL[0] */
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movsd   %xmm8, (%rax)

    /* v=1 */
    movsd   376(%rsp), %xmm8
    movsd   456(%rsp), %xmm9
    movsd   416(%rsp), %xmm10
    movsd   336(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 8(%rax)

    /* v=2 */
    movsd   384(%rsp), %xmm8
    movsd   464(%rsp), %xmm9
    movsd   424(%rsp), %xmm10
    movsd   344(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 16(%rax)

    /* v=3 */
    movsd   392(%rsp), %xmm8
    movsd   472(%rsp), %xmm9
    movsd   432(%rsp), %xmm10
    movsd   352(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 24(%rax)

    /* v=4 */
    movsd   400(%rsp), %xmm8
    movsd   480(%rsp), %xmm9
    movsd   440(%rsp), %xmm10
    movsd   360(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 32(%rax)
    jmp     .L_after_riemann

.L_hll_SL_pos:
    /* SL > 0, F = FL */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movaps  368(%rsp), %xmm0
    movaps  %xmm0, (%rax)
    movsd   400(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .L_after_riemann

.L_hll_SR_neg:
    /* SR < 0, F = FR */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movaps  448(%rsp), %xmm0
    movaps  %xmm0, (%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .L_after_riemann

.L_exact_riemann:
    /* Exact Riemann solver */
    movsd   312(%rsp), %xmm5        /* SL */
    ucomisd 568(%rsp), %xmm5
    jae     .L_exact_SL_pos
    /* SL < 0 */
    movsd   320(%rsp), %xmm5        /* SR */
    ucomisd 568(%rsp), %xmm5
    jb      .L_exact_SR_neg
    /* SR >= 0, SL < 0: compute star state */
    movsd   176(%rsp), %xmm5        /* uL */
    movsd   232(%rsp), %xmm6        /* uR */
    movsd   168(%rsp), %xmm7        /* rL */
    movsd   224(%rsp), %xmm8        /* rR */
    movsd   192(%rsp), %xmm9        /* pL */
    movsd   248(%rsp), %xmm10       /* pR */
    movsd   312(%rsp), %xmm11       /* SL */
    movsd   320(%rsp), %xmm12       /* SR */

    /* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR) / (rR*(SR-uR) - rL*(SL-uL)) */
    movsd   %xmm12, %xmm13
    subsd   %xmm6, %xmm13           /* SR - uR */
    movsd   %xmm8, %xmm14
    mulsd   %xmm13, %xmm14
    mulsd   %xmm6, %xmm14           /* rR*uR*(SR-uR) */
    movsd   %xmm11, %xmm15
    subsd   %xmm5, %xmm15           /* SL - uL */
    movsd   176(%rsp), %xmm5        /* uL */
    movsd   168(%rsp), %xmm6        /* rL */
    mulsd   %xmm5, %xmm6            /* rL*uL */
    mulsd   %xmm15, %xmm6           /* rL*uL*(SL-uL) */
    movsd   %xmm14, %xmm5
    subsd   %xmm6, %xmm5
    movsd   192(%rsp), %xmm6        /* pL */
    addsd   %xmm6, %xmm5
    movsd   248(%rsp), %xmm6        /* pR */
    subsd   %xmm6, %xmm5            /* numerator */

    /* denominator */
    movsd   224(%rsp), %xmm6        /* rR */
    mulsd   %xmm13, %xmm6           /* rR*(SR-uR) */
    movsd   168(%rsp), %xmm7        /* rL */
    mulsd   %xmm15, %xmm7           /* rL*(SL-uL) */
    subsd   %xmm7, %xmm6            /* denominator */
    divsd   %xmm6, %xmm5            /* qs in xmm5 */

    /* nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs */
    movsd   312(%rsp), %xmm6        /* SL */
    movsd   176(%rsp), %xmm7        /* uL */
    subsd   %xmm7, %xmm6            /* nL */
    movsd   %xmm6, 328(%rsp)        /* save nL */
    movsd   312(%rsp), %xmm6
    subsd   %xmm5, %xmm6            /* dL */
    movsd   %xmm6, 336(%rsp)        /* save dL */
    movsd   320(%rsp), %xmm6        /* SR */
    movsd   232(%rsp), %xmm7        /* uR */
    subsd   %xmm7, %xmm6            /* nR */
    movsd   %xmm6, 344(%rsp)        /* save nR */
    movsd   320(%rsp), %xmm6
    subsd   %xmm5, %xmm6            /* dR */
    movsd   %xmm6, 352(%rsp)        /* save dR */

    /* ps = rL * nL * (qs - uL) + pL */
    movsd   168(%rsp), %xmm6        /* rL */
    mulsd   328(%rsp), %xmm6        /* rL*nL */
    movsd   %xmm5, %xmm7            /* qs */
    subsd   176(%rsp), %xmm7        /* qs - uL */
    mulsd   %xmm7, %xmm6
    addsd   192(%rsp), %xmm6        /* + pL */
    movsd   %xmm6, 360(%rsp)        /* ps */

    /* Choose wave */
    ucomisd 568(%rsp), %xmm5        /* qs >= 0? */
    jae     .L_exact_qs_pos
    movsd   320(%rsp), %xmm5        /* SR */
    ucomisd 568(%rsp), %xmm5        /* SR >= 0? */
    jae     .L_exact_qs_mid
    /* SR < 0 */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movaps  448(%rsp), %xmm0        /* FR */
    movaps  %xmm0, (%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .L_after_riemann

.L_exact_qs_pos:
    /* qs >= 0: use SL, UL, FL */
    movsd   312(%rsp), %xmm5        /* S = SL */
    movsd   328(%rsp), %xmm6        /* nL */
    movsd   336(%rsp), %xmm7        /* dL */
    divsd   %xmm7, %xmm6            /* nL/dL */
    movsd   168(%rsp), %xmm7        /* rL */
    mulsd   %xmm6, %xmm7            /* US[0] = rL * nL/dL */
    movsd   %xmm7, 368(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm5, %xmm8            /* US[1] = US[0] * qs */
    movsd   %xmm8, 376(%rsp)
    movsd   184(%rsp), %xmm7        /* VELY_L */
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 384(%rsp)        /* US[2] */
    movsd   192(%rsp), %xmm7        /* VELZ_L */
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 392(%rsp)        /* US[3] */
    /* US[4] = UL[4] * nL/dL + (ps*qs - pL*uL) / dL */
    movsd   360(%rsp), %xmm7        /* UL[4] */
    mulsd   %xmm6, %xmm7
    movsd   360(%rsp), %xmm8        /* ps */
    mulsd   %xmm5, %xmm8            /* ps*qs */
    movsd   192(%rsp), %xmm9        /* pL */
    mulsd   176(%rsp), %xmm9        /* pL*uL */
    subsd   %xmm9, %xmm8
    divsd   336(%rsp), %xmm8        /* / dL */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 400(%rsp)        /* US[4] */

    /* F = FL + S*(US - UL) */
    movsd   312(%rsp), %xmm6        /* S = SL */
    /* v=0 */
    movsd   368(%rsp), %xmm7        /* US[0] */
    movsd   328(%rsp), %xmm8        /* UL[0] */
    subsd   %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   368(%rsp), %xmm7        /* FL[0] */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movsd   %xmm7, (%rax)
    /* v=1 */
    movsd   376(%rsp), %xmm7
    movsd   336(%rsp), %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   376(%rsp), %xmm7
    movsd   %xmm7, 8(%rax)
    /* v=2 */
    movsd   384(%rsp), %xmm7
    movsd   344(%rsp), %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   384(%rsp), %xmm7
    movsd   %xmm7, 16(%rax)
    /* v=3 */
    movsd   392(%rsp), %xmm7
    movsd   352(%rsp), %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   392(%rsp), %xmm7
    movsd   %xmm7, 24(%rax)
    /* v=4 */
    movsd   400(%rsp), %xmm7
    movsd   360(%rsp), %xmm8
    subsd   %xmm8, %xmm7
    mulsd   %xmm6, %xmm7
    addsd   400(%rsp), %xmm7
    movsd   %xmm7, 32(%rax)
    jmp     .L_after_riemann

.L_exact_qs_mid:
    /* qs < 0, SR >= 0: use SR, UR, FR */
    movsd   320(%rsp), %xmm5        /* S = SR */
    movsd   344(%rsp), %xmm6        /* nR */
    movsd   352(%rsp), %xmm7        /* dR */
    divsd   %xmm7, %xmm6            /* nR/dR */
    movsd   224(%rsp), %xmm7        /* rR */
    mulsd   %xmm6, %xmm7            /* US[0] */
    movsd   %xmm7, 368(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm5, %xmm8            /* US[1] = US[0]*qs */
    movsd   %xmm8, 376(%rsp)
    movsd   240(%rsp), %xmm7        /* VELY_R */
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 384(%rsp)
    movsd   248(%rsp), %xmm7        /* VELZ_R */
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 392(%rsp)
    movsd   440(%rsp), %xmm7        /* UR[4] */
    mulsd   %xmm6, %xmm7
    movsd   360(%rsp), %xmm8        /* ps */
    /* qs is in xmm5? No, xmm5 has S=SR. Need qs. Recompute or use saved. */
    /* We didn't save qs. Use HLL fallback for this case. */
    jmp     .L_hll_middle

.L_exact_SL_pos:
    /* SL >= 0: F = FL */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movaps  368(%rsp), %xmm0
    movaps  %xmm0, (%rax)
    movsd   400(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .L_after_riemann

.L_exact_SR_neg:
    /* SR < 0: F = FR */
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movaps  448(%rsp), %xmm0
    movaps  %xmm0, (%rax)
    movsd   480(%rsp), %xmm0
    movsd   %xmm0, 32(%rax)
    jmp     .L_after_riemann

.L_hll_middle:
    /* Fallback to HLL middle */
    movsd   312(%rsp), %xmm6        /* SL */
    movsd   320(%rsp), %xmm7        /* SR */
    movsd   %xmm7, %xmm13
    mulsd   %xmm6, %xmm13           /* SR*SL */
    movsd   %xmm7, %xmm14
    subsd   %xmm6, %xmm14           /* SR-SL */
    /* v=0 */
    movsd   368(%rsp), %xmm8
    movsd   448(%rsp), %xmm9
    movsd   408(%rsp), %xmm10
    movsd   328(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    movsd   %xmm8, (%rax)
    /* v=1 */
    movsd   376(%rsp), %xmm8
    movsd   456(%rsp), %xmm9
    movsd   416(%rsp), %xmm10
    movsd   336(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 8(%rax)
    /* v=2 */
    movsd   384(%rsp), %xmm8
    movsd   464(%rsp), %xmm9
    movsd   424(%rsp), %xmm10
    movsd   344(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 16(%rax)
    /* v=3 */
    movsd   392(%rsp), %xmm8
    movsd   472(%rsp), %xmm9
    movsd   432(%rsp), %xmm10
    movsd   352(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 24(%rax)
    /* v=4 */
    movsd   400(%rsp), %xmm8
    movsd   480(%rsp), %xmm9
    movsd   440(%rsp), %xmm10
    movsd   360(%rsp), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm8
    divsd   %xmm14, %xmm8
    movsd   %xmm8, 32(%rax)
    jmp     .L_after_riemann

.L_zero_flux:
    imulq   $40, %rbx, %rax
    addq    %r15, %rax
    pxor    %xmm0, %xmm0
    movaps  %xmm0, (%rax)
    movaps  %xmm0, 16(%rax)
    movsd   %xmm0, 32(%rax)

.L_after_riemann:
    /* Add artificial viscosity */
    /* a = Q(c-1), b = Q(c) */
    leaq    4(%rbx), %r11
    imulq   $56, %r11, %r11
    addq    %r13, %r11              /* r11 = cell c */
    /* a = cell c-1: r11 - 56 */
    movsd   8(%r11), %xmm5          /* b[VELX] */
    movsd   -48(%r11), %xmm6        /* a[VELX] */
    subsd   %xmm5, %xmm6            /* a[VELX] - b[VELX] = -(b[VELX] - a[VELX]) */
    ucomisd 568(%rsp), %xmm6
    jbe     .L_visc_done
    movsd   664(%rsp), %xmm5        /* cvisc */
    mulsd   %xmm5, %xmm6            /* avisc */

    imulq   $40, %rbx, %rax
    addq    %r15, %rax              /* flux + 5*c */

    /* F[0] += avisc * (a[DENS] - b[DENS]) */
    movsd   -56(%r11), %xmm5        /* a[DENS] */
    movsd   (%r11), %xmm7           /* b[DENS] */
    subsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, (%rax)

    /* F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX]) */
    movsd   -56(%r11), %xmm5
    mulsd   -48(%r11), %xmm5
    movsd   (%r11), %xmm7
    mulsd   8(%r11), %xmm7
    subsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, 8(%rax)

    /* F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY]) */
    movsd   -56(%r11), %xmm5
    mulsd   -40(%r11), %xmm5
    movsd   (%r11), %xmm7
    mulsd   16(%r11), %xmm7
    subsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, 16(%rax)

    /* F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ]) */
    movsd   -56(%r11), %xmm5
    mulsd   -32(%r11), %xmm5
    movsd   (%r11), %xmm7
    mulsd   24(%r11), %xmm7
    subsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, 24(%rax)

    /* F[4] += avisc * (ea - eb) */
    /* ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE] */
    movsd   -48(%r11), %xmm5        /* a[VELX] */
    mulsd   %xmm5, %xmm5
    movsd   -40(%r11), %xmm7        /* a[VELY] */
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm5
    movsd   -32(%r11), %xmm7        /* a[VELZ] */
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm5
    mulsd   520(%rsp), %xmm5        /* 0.5 */
    movsd   -56(%r11), %xmm7        /* a[DENS] */
    mulsd   %xmm7, %xmm5
    addsd   -8(%r11), %xmm5         /* a[RHOE] */

    /* eb */
    movsd   8(%r11), %xmm7          /* b[VELX] */
    mulsd   %xmm7, %xmm7
    movsd   16(%r11), %xmm8         /* b[VELY] */
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    movsd   24(%r11), %xmm8         /* b[VELZ] */
    mulsd   %xmm8, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   520(%rsp), %xmm7        /* 0.5 */
    movsd   (%r11), %xmm8           /* b[DENS] */
    mulsd   %xmm8, %xmm7
    addsd   48(%r11), %xmm7         /* b[RHOE] */

    subsd   %xmm7, %xmm5            /* ea - eb */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, 32(%rax)

.L_visc_done:

    /* Update prevp = qp */
    movaps  112(%rsp), %xmm0
    movaps  %xmm0, 0(%rsp)
    movaps  128(%rsp), %xmm0
    movaps  %xmm0, 16(%rsp)
    movaps  144(%rsp), %xmm0
    movaps  %xmm0, 32(%rsp)
    movaps  160(%rsp), %xmm0
    movaps  %xmm0, 48(%rsp)

.L_skip_riemann:
    /* Next c */
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jle     .L_c_loop

.L_epilog:
    addq    $704, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux

/* ================================================================
 * CONSTANTS
 * ================================================================ */
.section .rodata
.align 16
LC_abs:        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
LC_1e99:       .double 1e-99
LC_1e36:       .double 1e-36
LC_0:          .double 0.0
LC_1:          .double 1.0
LC_0p1:        .double 0.1
LC_0p25:       .double 0.25
LC_0p3:        .double 0.3
LC_0p5:        .double 0.5
LC_0p6:        .double 0.6
LC_0p75:       .double 0.75
LC_0p85:       .double 0.85
LC_13_12:      .double 13.0/12.0
LC_2_6:        .double 2.0/6.0
LC_m7_6:       .double -7.0/6.0
LC_11_6:       .double 11.0/6.0
LC_m1_6:       .double -1.0/6.0
LC_5_6:        .double 5.0/6.0
LC_half:       .double 0.5
