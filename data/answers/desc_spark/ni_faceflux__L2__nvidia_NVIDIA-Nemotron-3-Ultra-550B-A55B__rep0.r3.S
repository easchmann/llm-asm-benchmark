.section .rodata
.align 32
LCONST:
    .double 0.33333333333333331   /* 0: 1/3 */
    .double 1.1666666666666667    /* 1: 7/6 */
    .double 1.8333333333333333    /* 2: 11/6 */
    .double 0.16666666666666666   /* 3: 1/6 */
    .double 0.8333333333333334    /* 4: 5/6 */
    .double 1.0833333333333333    /* 5: 13/12 */
    .double 0.25                  /* 6: 1/4 */
    .double 0.1                   /* 7: g+0 */
    .double 0.6                   /* 8: g+1 */
    .double 0.3                   /* 9: g+2 */
    .double 0.3                   /* 10: g-0 */
    .double 0.6                   /* 11: g-1 */
    .double 0.1                   /* 12: g-2 */
    .double 1e-36                 /* 13: eps_weno */
    .double 1e-99                 /* 14: eta */
    .double 0.85                  /* 15: 0.85 */
    .double 0.75                  /* 16: 0.75 */
    .double 0.25                  /* 17: 0.25 */
    .double 0.5                   /* 18: 0.5 */
    .double 1.0                   /* 19: 1.0 */
    .double 0.0                   /* 20: 0.0 */
    .double -1.1666666666666667   /* 21: -7/6 */
    .double -0.16666666666666666  /* 22: -1/6 */
    .double -1.8333333333333333   /* 23: -11/6 */
    .double -0.8333333333333334   /* 24: -5/6 */
    .double 0.1                   /* 25: 0.1 (denom a) */
    .double 0.5                   /* 26: 0.5 (denom f) */

.section .text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $1536, %rsp            /* Stack frame */

    /* Save args */
    movq    %rdi, -8(%rbp)         /* n */
    movq    %rsi, -16(%rbp)        /* q */
    movq    %rdx, -24(%rbp)        /* shock */
    movq    %rcx, -32(%rbp)        /* hybrid */
    movq    %r8,  -40(%rbp)        /* flux */
    movsd   %xmm0, -48(%rbp)       /* tiny */
    movsd   %xmm1, -56(%rbp)       /* smalldens */
    movsd   %xmm2, -64(%rbp)       /* smallpres */
    movsd   %xmm3, -72(%rbp)       /* cvisc */

    leaq    LCONST(%rip), %r15     /* Constants base */
    movq    -8(%rbp), %r10         /* n */
    movq    -16(%rbp), %r11        /* q */
    movq    -24(%rbp), %r12        /* shock */
    movq    -40(%rbp), %r13        /* flux */
    movl    -32(%rbp), %r14d       /* hybrid */

    xorl    %edi, %edi             /* f = 0 */
.loop_face:
    /* ---- Load 6 cells (indices f-3 .. f+2) into window at %rsp (42 doubles = 336 bytes) ---- */
    /* q base = r11 + 56*f */
    movq    %rdi, %rax
    imulq   $56, %rax
    addq    %r11, %rax             /* %rax = q + 56*f */

    /* Load 42 doubles with a loop */
    movq    $42, %rcx
    leaq    (%rsp), %rdx
.load_loop:
    movsd   (%rax), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .load_loop

    /* ---- Load shock[f] and shock[f+1] ---- */
    movq    (%r12,%rdi,8), %rax
    movq    %rax, 336(%rsp)        /* shock_A */
    movq    8(%r12,%rdi,8), %rax
    movq    %rax, 344(%rsp)        /* shock_B */

    /* ---- Compute f_A (cell A = window index 2) ---- */
    /* Offsets in window: cell k at 56*k. var v at 8*v. */
    /* p at v=4 (offset 32), u at v=1 (offset 8), gamma at v=5 (offset 40) */
    /* Cell A (k=2): base 112. p_A=144, u_A=120, gamma_A=152 */
    /* Neighbors: p_Am2=32(k=0), p_Am1=88(k=1), p_Ap1=200(k=3), p_Ap2=256(k=4) */
    /* u_Ap1=176(k=3) */
    movsd   32(%rsp), %xmm0        /* p_Am2 */
    movsd   88(%rsp), %xmm1        /* p_Am1 */
    movsd   200(%rsp), %xmm2       /* p_Ap1 */
    movsd   256(%rsp), %xmm3       /* p_Ap2 */
    movsd   120(%rsp), %xmm4       /* u_A */
    movsd   176(%rsp), %xmm5       /* u_Ap1 */
    movsd   152(%rsp), %xmm6       /* gamma_A */
    movsd   144(%rsp), %xmm7       /* p_A */

    /* Delta_p_A = |p_Ap1 - p_Am1| */
    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    sqrtsd  %xmm2, %xmm2           /* |diff| */
    movsd   %xmm2, 352(%rsp)       /* Delta_p_A */

    /* denom_A = max(eta, |p_Ap2 - p_Am2|) */
    movsd   %xmm0, %xmm1           /* p_Am2 */
    movsd   %xmm3, %xmm0           /* p_Ap2 */
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   112(%r15), %xmm1       /* eta (index 14*8=112) */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)       /* denom_A */

    /* b_A = Delta_p_A / denom_A */
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 368(%rsp)       /* b_A */

    /* Z_A = Delta_p_A / (gamma_A * p_A) */
    mulsd   %xmm7, %xmm6
    movsd   352(%rsp), %xmm0       /* Delta_p_A */
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 376(%rsp)       /* Z_A */

    /* a_A = max(0, min(1, (0.85 - b_A) / 0.1)) */
    movsd   120(%r15), %xmm0       /* 0.85 */
    subsd   %xmm2, %xmm0           /* 0.85 - b_A */
    movsd   200(%r15), %xmm1       /* 0.1 */
    divsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 384(%rsp)       /* a_A */

    /* f_A = (u_Ap1 < u_A) ? max(a_A, min(1, (0.75 - Z_A)/0.5)) : 1 */
    ucomisd %xmm5, %xmm4
    ja      .fA_eq_1
    movsd   128(%r15), %xmm0       /* 0.75 */
    subsd   376(%rsp), %xmm0       /* 0.75 - Z_A */
    movsd   208(%r15), %xmm1       /* 0.5 */
    divsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    maxsd   384(%rsp), %xmm0       /* max(a_A, ...) */
    movsd   %xmm0, 392(%rsp)       /* f_A */
    jmp     .fA_done
.fA_eq_1:
    movsd   152(%r15), %xmm0       /* 1.0 */
    movsd   %xmm0, 392(%rsp)       /* f_A = 1 */
.fA_done:

    /* ---- Compute f_B (cell B = window index 3) ---- */
    /* Cell B (k=3): base 168. p_B=200, u_B=176, gamma_B=208 */
    /* Neighbors: p_Bm2=88(k=1), p_Bm1=144(k=2), p_Bp1=256(k=4), p_Bp2=328(k=5) */
    /* u_Bp1=232(k=4) */
    movsd   88(%rsp), %xmm0        /* p_Bm2 */
    movsd   144(%rsp), %xmm1       /* p_Bm1 */
    movsd   256(%rsp), %xmm2       /* p_Bp1 */
    movsd   328(%rsp), %xmm3       /* p_Bp2 */
    movsd   176(%rsp), %xmm4       /* u_B */
    movsd   232(%rsp), %xmm5       /* u_Bp1 */
    movsd   208(%rsp), %xmm6       /* gamma_B */
    movsd   200(%rsp), %xmm7       /* p_B */

    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, 400(%rsp)       /* Delta_p_B */

    movsd   %xmm0, %xmm1
    movsd   %xmm3, %xmm0
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   112(%r15), %xmm1       /* eta */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 408(%rsp)       /* denom_B */

    divsd   %xmm0, %xmm2
    movsd   %xmm2, 416(%rsp)       /* b_B */

    mulsd   %xmm7, %xmm6
    movsd   400(%rsp), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 424(%rsp)       /* Z_B */

    movsd   120(%r15), %xmm0       /* 0.85 */
    subsd   %xmm2, %xmm0
    movsd   200(%r15), %xmm1       /* 0.1 */
    divsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 432(%rsp)       /* a_B */

    ucomisd %xmm5, %xmm4
    ja      .fB_eq_1
    movsd   128(%r15), %xmm0       /* 0.75 */
    subsd   424(%rsp), %xmm0
    movsd   208(%r15), %xmm1       /* 0.5 */
    divsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    maxsd   432(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)       /* f_B */
    jmp     .fB_done
.fB_eq_1:
    movsd   152(%r15), %xmm0
    movsd   %xmm0, 440(%rsp)       /* f_B = 1 */
.fB_done:

    /* ---- Reconstruction Loop over v = 0..6 ---- */
    /* Qplus_A at 448(%rsp) (7 doubles), Qminus_B at 504(%rsp) */
    xorl    %ecx, %ecx             /* v = 0 */
.recon_loop:
    /* Load q0..q5 for this variable v into temps at 560(%rsp) (6 doubles) */
    /* window[cell*7 + v] = cell*56 + v*8 */
    leaq    (%rsp,%rcx,8), %rax    /* base for v */
    movsd   (%rax), %xmm0
    movsd   %xmm0, 560(%rsp)       /* q0 (cell -3) */
    movsd   56(%rax), %xmm0
    movsd   %xmm0, 568(%rsp)       /* q1 (cell -2) */
    movsd   112(%rax), %xmm0
    movsd   %xmm0, 576(%rsp)       /* q2 (cell -1) */
    movsd   168(%rax), %xmm0
    movsd   %xmm0, 584(%rsp)       /* q3 (cell 0)  <- Center for A */
    movsd   224(%rax), %xmm0
    movsd   %xmm0, 592(%rsp)       /* q4 (cell 1)  <- Center for B */
    movsd   280(%rax), %xmm0
    movsd   %xmm0, 600(%rsp)       /* q5 (cell 2) */

    /* --- Reconstruct for Cell A (index 3 in window, q3=center) --- */
    /* Stencil: qm2=q1, qm1=q2, q0=q3, q1=q4, q2=q5 */
    movsd   568(%rsp), %xmm0       /* qm2 */
    movsd   576(%rsp), %xmm1       /* qm1 */
    movsd   584(%rsp), %xmm2       /* q0 */
    movsd   592(%rsp), %xmm3       /* q1 */
    movsd   600(%rsp), %xmm4       /* q2 */
    movsd   392(%rsp), %xmm5       /* f_A */

    /* Cell A: Compute qplus_A */
    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movsd   (%r15), %xmm6          /* 1/3 */
    mulsd   %xmm0, %xmm6
    movsd   8(%r15), %xmm7         /* 7/6 */
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   16(%r15), %xmm7        /* 11/6 */
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6           /* P1 in xmm6 */

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1 */
    movsd   24(%r15), %xmm7        /* 1/6 (index 3) */
    mulsd   %xmm1, %xmm7
    xorpd   176(%r15), %xmm7       /* -1/6 (index 22) */
    movsd   32(%r15), %xmm8        /* 5/6 (index 4) */
    mulsd   %xmm2, %xmm8
    movsd   (%r15), %xmm9          /* 1/3 */
    mulsd   %xmm3, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7           /* P2 in xmm7 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd   (%r15), %xmm8          /* 1/3 */
    mulsd   %xmm2, %xmm8
    movsd   32(%r15), %xmm9        /* 5/6 */
    mulsd   %xmm3, %xmm9
    movsd   24(%r15), %xmm10       /* 1/6 */
    mulsd   %xmm4, %xmm10
    xorpd   176(%r15), %xmm10      /* -1/6 */
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8          /* P3 in xmm8 */

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movsd   24(%r15), %xmm9        /* 1/6 */
    mulsd   %xmm0, %xmm9
    xorpd   176(%r15), %xmm9       /* -1/6 */
    movsd   32(%r15), %xmm10       /* 5/6 */
    mulsd   %xmm1, %xmm10
    movsd   (%r15), %xmm11         /* 1/3 */
    mulsd   %xmm2, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9          /* M1 in xmm9 */

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1 */
    movsd   (%r15), %xmm10         /* 1/3 */
    mulsd   %xmm1, %xmm10
    movsd   32(%r15), %xmm11       /* 5/6 */
    mulsd   %xmm2, %xmm11
    movsd   24(%r15), %xmm12       /* 1/6 */
    mulsd   %xmm3, %xmm12
    xorpd   176(%r15), %xmm12      /* -1/6 */
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10         /* M2 in xmm10 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd   16(%r15), %xmm11       /* 11/6 */
    mulsd   %xmm2, %xmm11
    movsd   8(%r15), %xmm12        /* 7/6 */
    mulsd   %xmm3, %xmm12
    xorpd   168(%r15), %xmm12      /* -7/6 (index 21) */
    movsd   (%r15), %xmm13         /* 1/3 */
    mulsd   %xmm4, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11         /* M3 in xmm11 */

    /* Beta1 = 13/12 (qm2 - 2qm1 + q0)^2 + 1/4 (qm2 - 4qm1 + 3q0)^2 */
    movsd   %xmm0, %xmm12          /* qm2 */
    movsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13          /* 2qm1 */
    subsd   %xmm13, %xmm12         /* qm2 - 2qm1 */
    addsd   %xmm2, %xmm12          /* + q0 */
    mulsd   %xmm12, %xmm12
    movsd   40(%r15), %xmm13       /* 13/12 (index 5) */
    mulsd   %xmm13, %xmm12

    movsd   %xmm0, %xmm13          /* qm2 */
    movsd   %xmm1, %xmm14
    addsd   %xmm1, %xmm14          /* 2qm1 */
    addsd   %xmm14, %xmm14         /* 4qm1 */
    subsd   %xmm14, %xmm13         /* qm2 - 4qm1 */
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14          /* 2q0 */
    addsd   %xmm2, %xmm14          /* 3q0 */
    addsd   %xmm14, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   48(%r15), %xmm14       /* 1/4 (index 6) */
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12         /* Beta1 in xmm12 */

    /* Beta2 = 13/12 (qm1 - 2q0 + q1)^2 + 1/4 (qm1 - q1)^2 */
    movsd   %xmm1, %xmm13          /* qm1 */
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14          /* 2q0 */
    subsd   %xmm14, %xmm13         /* qm1 - 2q0 */
    addsd   %xmm3, %xmm13          /* + q1 */
    mulsd   %xmm13, %xmm13
    movsd   40(%r15), %xmm14       /* 13/12 */
    mulsd   %xmm14, %xmm13

    movsd   %xmm1, %xmm14          /* qm1 */
    subsd   %xmm3, %xmm14          /* qm1 - q1 */
    mulsd   %xmm14, %xmm14
    movsd   48(%r15), %xmm15       /* 1/4 */
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm13         /* Beta2 in xmm13 */

    /* Beta3 = 13/12 (q0 - 2q1 + q2)^2 + 1/4 (3q0 - 4q1 + q2)^2 */
    movsd   %xmm2, %xmm14          /* q0 */
    movsd   %xmm3, %xmm15
    addsd   %xmm3, %xmm15          /* 2q1 */
    subsd   %xmm15, %xmm14         /* q0 - 2q1 */
    addsd   %xmm4, %xmm14          /* + q2 */
    mulsd   %xmm14, %xmm14
    movsd   40(%r15), %xmm15       /* 13/12 */
    mulsd   %xmm15, %xmm14

    movsd   %xmm2, %xmm15          /* q0 */
    addsd   %xmm2, %xmm15          /* 2q0 */
    addsd   %xmm2, %xmm15          /* 3q0 */
    movsd   %xmm3, %xmm0
    addsd   %xmm3, %xmm0           /* 2q1 */
    addsd   %xmm0, %xmm0           /* 4q1 */
    subsd   %xmm0, %xmm15          /* 3q0 - 4q1 */
    addsd   %xmm4, %xmm15          /* + q2 */
    mulsd   %xmm15, %xmm15
    movsd   48(%r15), %xmm0        /* 1/4 */
    mulsd   %xmm0, %xmm15
    addsd   %xmm15, %xmm14         /* Beta3 in xmm14 */

    /* tau5 = |Beta1 - Beta3| */
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    sqrtsd  %xmm15, %xmm15         /* tau5 in xmm15 */

    /* Alpha Plus (g+ = 0.1, 0.6, 0.3) */
    movsd   104(%r15), %xmm0       /* eps_weno (1e-36) */
    /* a1 = g+0 * (1 + tau5/(b1+eps)) */
    movsd   %xmm12, %xmm1          /* b1 */
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm2          /* tau5 */
    divsd   %xmm1, %xmm2
    addsd   152(%r15), %xmm2       /* 1.0 */
    movsd   56(%r15), %xmm1        /* g+0 (0.1) */
    mulsd   %xmm1, %xmm2           /* a1+ in xmm2 */

    /* a2 = g+1 * (1 + tau5/(b2+eps)) */
    movsd   %xmm13, %xmm1          /* b2 */
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm3          /* tau5 */
    divsd   %xmm1, %xmm3
    addsd   152(%r15), %xmm3
    movsd   64(%r15), %xmm1        /* g+1 (0.6) */
    mulsd   %xmm1, %xmm3           /* a2+ in xmm3 */

    /* a3 = g+2 * (1 + tau5/(b3+eps)) */
    movsd   %xmm14, %xmm1          /* b3 */
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm4          /* tau5 */
    divsd   %xmm1, %xmm4
    addsd   152(%r15), %xmm4
    movsd   72(%r15), %xmm1        /* g+2 (0.3) */
    mulsd   %xmm1, %xmm4           /* a3+ in xmm4 */

    /* Sum a+ */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2           /* sum in xmm2 */

    /* Omega+ = a+/sum */
    divsd   %xmm2, %xmm3           /* o2+ */
    divsd   %xmm2, %xmm4           /* o3+ */
    movsd   %xmm2, %xmm0           /* sum */
    divsd   %xmm0, %xmm2           /* o1+ = a1+/sum (xmm2 was a1+) */

    /* qplus = f_A * (o1+*P1 + o2+*P2 + o3+*P3) + (1-f_A)*q0 */
    mulsd   %xmm6, %xmm2           /* o1+ * P1 */
    mulsd   %xmm7, %xmm3           /* o2+ * P2 */
    mulsd   %xmm8, %xmm4           /* o3+ * P3 */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2           /* sum_oP in xmm2 */
    mulsd   %xmm5, %xmm2           /* f_A * sum_oP */
    movsd   152(%r15), %xmm3       /* 1.0 */
    subsd   %xmm5, %xmm3           /* 1 - f_A */
    /* FIX: mulsd %xmm3, 584(%rsp) -> load, mul, add */
    movsd   584(%rsp), %xmm7       /* load q0 */
    mulsd   %xmm3, %xmm7           /* (1-f_A)*q0 */
    addsd   %xmm7, %xmm2           /* qplus_A in xmm2 */

    /* Store qplus_A */
    leaq    448(%rsp,%rcx,8), %rax
    movsd   %xmm2, (%rax)

    /* --- Cell B Minus Reconstruction --- */
    /* Stencil for B (center q4 at 592): qm2=q1(568), qm1=q2(576), q0=q3(584), q1=q4(592), q2=q5(600) */
    movsd   568(%rsp), %xmm0       /* qm2 */
    movsd   576(%rsp), %xmm1       /* qm1 */
    movsd   584(%rsp), %xmm2       /* q0 */
    movsd   592(%rsp), %xmm3       /* q1 */
    movsd   600(%rsp), %xmm4       /* q2 */
    movsd   440(%rsp), %xmm5       /* f_B */

    /* Recompute P1..M3 for this stencil */
    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movsd   (%r15), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   8(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   16(%r15), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6           /* P1 */

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1 */
    movsd   24(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    xorpd   176(%r15), %xmm7
    movsd   32(%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   (%r15), %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7           /* P2 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd   (%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   32(%r15), %xmm9
    mulsd   %xmm3, %xmm9
    movsd   24(%r15), %xmm10
    mulsd   %xmm4, %xmm10
    xorpd   176(%r15), %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8          /* P3 */

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movsd   24(%r15), %xmm9
    mulsd   %xmm0, %xmm9
    xorpd   176(%r15), %xmm9
    movsd   32(%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   (%r15), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9          /* M1 */

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1 */
    movsd   (%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   32(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   24(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   176(%r15), %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10         /* M2 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd   16(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   8(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   168(%r15), %xmm12
    movsd   (%r15), %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11         /* M3 */

    /* Beta1 */
    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    addsd   %xmm1, %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm2, %xmm12
    mulsd   %xmm12, %xmm12
    movsd   40(%r15), %xmm13
    mulsd   %xmm13, %xmm12
    movsd   %xmm0, %xmm13
    movsd   %xmm1, %xmm14
    addsd   %xmm1, %xmm14
    addsd   %xmm14, %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   48(%r15), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12         /* Beta1 */

    /* Beta2 */
    movsd   %xmm1, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    movsd   40(%r15), %xmm14
    mulsd   %xmm14, %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   48(%r15), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm13         /* Beta2 */

    /* Beta3 */
    movsd   %xmm2, %xmm14
    movsd   %xmm3, %xmm15
    addsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm14, %xmm14
    movsd   40(%r15), %xmm15
    mulsd   %xmm15, %xmm14
    movsd   %xmm2, %xmm15
    addsd   %xmm2, %xmm15
    addsd   %xmm2, %xmm15
    movsd   %xmm3, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm15
    addsd   %xmm4, %xmm15
    mulsd   %xmm15, %xmm15
    movsd   48(%r15), %xmm0
    mulsd   %xmm0, %xmm15
    addsd   %xmm15, %xmm14         /* Beta3 */

    /* tau5 = |Beta1 - Beta3| */
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    sqrtsd  %xmm15, %xmm15

    /* Alpha Minus (g- = 0.3, 0.6, 0.1) */
    movsd   104(%r15), %xmm0       /* eps */
    /* a1 = g-0 * (1 + tau5/(b1+eps)) */
    movsd   %xmm12, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm2
    divsd   %xmm1, %xmm2
    addsd   152(%r15), %xmm2
    movsd   80(%r15), %xmm1        /* g-0 (0.3) */
    mulsd   %xmm1, %xmm2           /* a1- */

    /* a2 = g-1 * (1 + tau5/(b2+eps)) */
    movsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm3
    divsd   %xmm1, %xmm3
    addsd   152(%r15), %xmm3
    movsd   88(%r15), %xmm1        /* g-1 (0.6) */
    mulsd   %xmm1, %xmm3           /* a2- */

    /* a3 = g-2 * (1 + tau5/(b3+eps)) */
    movsd   %xmm14, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm4
    divsd   %xmm1, %xmm4
    addsd   152(%r15), %xmm4
    movsd   96(%r15), %xmm1        /* g-2 (0.1) */
    mulsd   %xmm1, %xmm4           /* a3- */

    /* Sum a- */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2           /* sum in xmm2 */

    /* Omega- = a-/sum */
    divsd   %xmm2, %xmm3           /* o2- */
    divsd   %xmm2, %xmm4           /* o3- */
    movsd   %xmm2, %xmm0
    divsd   %xmm0, %xmm2           /* o1- */

    /* qminus = f_B * (o1-*M1 + o2-*M2 + o3-*M3) + (1-f_B)*q0 */
    mulsd   %xmm9, %xmm2           /* o1- * M1 */
    mulsd   %xmm10, %xmm3          /* o2- * M2 */
    mulsd   %xmm11, %xmm4          /* o3- * M3 */
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2           /* sum_oM */
    mulsd   %xmm5, %xmm2           /* f_B * sum_oM */
    movsd   152(%r15), %xmm3       /* 1.0 */
    subsd   %xmm5, %xmm3           /* 1-f_B */
    /* FIX: mulsd %xmm3, 584(%rsp) -> load q0 for B (592), mul, add */
    movsd   592(%rsp), %xmm7       /* load q0 for B */
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm2           /* qminus_B in xmm2 */

    /* Store qminus_B */
    leaq    504(%rsp,%rcx,8), %rax
    movsd   %xmm2, (%rax)

    /* Next variable */
    incl    %ecx
    cmpl    $7, %ecx
    jne     .recon_loop

    /* ---- Face States ---- */
    /* Qplus_A at 448..496 (7 doubles): rho, ux, uy, uz, p, gamma, eps */
    /* Qminus_B at 504..552 (7 doubles) */
    /* Load Left (A) state */
    movsd   448(%rsp), %xmm0       /* rho_L */
    movsd   456(%rsp), %xmm1       /* u_L */
    movsd   464(%rsp), %xmm2       /* v_L */
    movsd   472(%rsp), %xmm3       /* w_L */
    movsd   480(%rsp), %xmm4       /* p_L */
    movsd   488(%rsp), %xmm5       /* gamma_L */
    movsd   496(%rsp), %xmm6       /* eps_L */
    /* Load Right (B) state */
    movsd   504(%rsp), %xmm7       /* rho_R */
    movsd   512(%rsp), %xmm8       /* u_R */
    movsd   520(%rsp), %xmm9       /* v_R */
    movsd   528(%rsp), %xmm10      /* w_R */
    movsd   536(%rsp), %xmm11      /* p_R */
    movsd   544(%rsp), %xmm12      /* gamma_R */
    movsd   552(%rsp), %xmm13      /* eps_R */

    /* Density/Pressure floor */
    movsd   -56(%rbp), %xmm14      /* smalldens */
    movsd   -64(%rbp), %xmm15      /* smallpres */
    maxsd   %xmm14, %xmm0          /* rho_L */
    maxsd   %xmm14, %xmm7          /* rho_R */
    maxsd   %xmm15, %xmm4          /* p_L */
    maxsd   %xmm15, %xmm11         /* p_R */

    /* Shock flag H */
    movq    336(%rsp), %rax        /* shock_A */
    movq    344(%rsp), %rdx        /* shock_B */
    orq     %rdx, %rax
    testq   %rax, %rax
    setne   %al
    movzbl  %al, %eax
    movl    %eax, 1520(%rsp)       /* H flag (0/1) - moved from 560 */

    /* ---- Riemann Solve ---- */
    /* Check tiny */
    movsd   -48(%rbp), %xmm14      /* tiny */
    ucomisd %xmm14, %xmm0
    jbe     .riemann_zero_check_r
    ucomisd %xmm14, %xmm7
    jbe     .riemann_zero_check_r
    ucomisd %xmm14, %xmm4
    jbe     .riemann_zero_check_r
    ucomisd %xmm14, %xmm11
    ja      .riemann_normal
.riemann_zero_check_r:
    /* Zero flux */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 600(%rsp)       /* F0 */
    movsd   %xmm0, 608(%rsp)       /* F1 */
    movsd   %xmm0, 616(%rsp)       /* F2 */
    movsd   %xmm0, 624(%rsp)       /* F3 */
    movsd   %xmm0, 632(%rsp)       /* F4 */
    jmp     .viscosity_step

.riemann_normal:
    /* Compute a^2 = gamma * p / rho */
    movsd   %xmm5, %xmm14          /* gamma_L */
    mulsd   %xmm4, %xmm14          /* gamma_L * p_L */
    divsd   %xmm0, %xmm14          /* a2_L */
    sqrtsd  %xmm14, %xmm14         /* c_L */
    movsd   %xmm12, %xmm15         /* gamma_R */
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15         /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm1, %xmm2           /* u_L */
    subsd   %xmm14, %xmm2          /* u_L - c_L */
    movsd   %xmm8, %xmm3           /* u_R */
    subsd   %xmm15, %xmm3          /* u_R - c_R */
    minsd   %xmm3, %xmm2           /* S_L in xmm2 */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm1, %xmm3
    addsd   %xmm14, %xmm3
    movsd   %xmm8, %xmm14
    addsd   %xmm15, %xmm14
    maxsd   %xmm14, %xmm3          /* S_R in xmm3 */

    /* Spill L/R state to stack slots 640.. */
    movsd   %xmm0, 640(%rsp)       /* rho_L */
    movsd   %xmm1, 648(%rsp)       /* u_L */
    movsd   %xmm2, 656(%rsp)       /* v_L */
    movsd   %xmm3, 664(%rsp)       /* w_L */
    movsd   %xmm4, 672(%rsp)       /* p_L */
    movsd   %xmm5, 680(%rsp)       /* gamma_L */
    movsd   %xmm6, 688(%rsp)       /* eps_L */
    movsd   %xmm7, 696(%rsp)       /* rho_R */
    movsd   %xmm8, 704(%rsp)       /* u_R */
    movsd   %xmm9, 712(%rsp)       /* v_R */
    movsd   %xmm10, 720(%rsp)      /* w_R */
    movsd   %xmm11, 728(%rsp)      /* p_R */
    movsd   %xmm12, 736(%rsp)      /* gamma_R */
    movsd   %xmm13, 744(%rsp)      /* eps_R */
    movsd   %xmm2, 752(%rsp)       /* S_L */
    movsd   %xmm3, 760(%rsp)       /* S_R */

    /* Recompute c_L, c_R */
    movsd   680(%rsp), %xmm0       /* gamma_L */
    mulsd   672(%rsp), %xmm0
    divsd   640(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0           /* c_L */
    movsd   736(%rsp), %xmm1
    mulsd   728(%rsp), %xmm1
    divsd   696(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1           /* c_R */
    movsd   %xmm0, 768(%rsp)       /* c_L */
    movsd   %xmm1, 776(%rsp)       /* c_R */

    /* E_L */
    movsd   648(%rsp), %xmm0       /* u_L */
    mulsd   %xmm0, %xmm0
    movsd   656(%rsp), %xmm1       /* v_L */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   664(%rsp), %xmm1       /* w_L */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   640(%rsp), %xmm0       /* rho * |u|^2 */
    mulsd   144(%r15), %xmm0       /* 0.5 (FIXED: was 160) */
    addsd   688(%rsp), %xmm0       /* + eps_L */
    movsd   %xmm0, 784(%rsp)       /* E_L */

    /* E_R */
    movsd   704(%rsp), %xmm0       /* u_R */
    mulsd   %xmm0, %xmm0
    movsd   712(%rsp), %xmm1       /* v_R */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   720(%rsp), %xmm1       /* w_R */
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   696(%rsp), %xmm0
    mulsd   144(%r15), %xmm0       /* 0.5 (FIXED: was 160) */
    addsd   744(%rsp), %xmm0
    movsd   %xmm0, 792(%rsp)       /* E_R */

    /* U_L = (rho, rho*u, rho*v, rho*w, E) */
    movsd   640(%rsp), %xmm0       /* rho_L */
    movsd   %xmm0, 800(%rsp)       /* U_L0 */
    mulsd   648(%rsp), %xmm0
    movsd   %xmm0, 808(%rsp)       /* U_L1 */
    movsd   640(%rsp), %xmm0
    mulsd   656(%rsp), %xmm0
    movsd   %xmm0, 816(%rsp)       /* U_L2 */
    movsd   640(%rsp), %xmm0
    mulsd   664(%rsp), %xmm0
    movsd   %xmm0, 824(%rsp)       /* U_L3 */
    movsd   784(%rsp), %xmm0
    movsd   %xmm0, 832(%rsp)       /* U_L4 */

    /* U_R */
    movsd   696(%rsp), %xmm0
    movsd   %xmm0, 840(%rsp)
    mulsd   704(%rsp), %xmm0
    movsd   %xmm0, 848(%rsp)
    movsd   696(%rsp), %xmm0
    mulsd   712(%rsp), %xmm0
    movsd   %xmm0, 856(%rsp)
    movsd   696(%rsp), %xmm0
    mulsd   720(%rsp), %xmm0
    movsd   %xmm0, 864(%rsp)
    movsd   792(%rsp), %xmm0
    movsd   %xmm0, 872(%rsp)

    /* F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    movsd   808(%rsp), %xmm0       /* rho*u */
    movsd   %xmm0, 880(%rsp)       /* F_L0 */
    movsd   648(%rsp), %xmm1       /* u */
    mulsd   %xmm0, %xmm1           /* rho*u^2 */
    addsd   672(%rsp), %xmm1       /* +p */
    movsd   %xmm1, 888(%rsp)       /* F_L1 */
    movsd   648(%rsp), %xmm1
    mulsd   656(%rsp), %xmm1       /* u*v */
    mulsd   640(%rsp), %xmm1       /* rho*u*v */
    movsd   %xmm1, 896(%rsp)       /* F_L2 */
    movsd   648(%rsp), %xmm1
    mulsd   664(%rsp), %xmm1
    mulsd   640(%rsp), %xmm1
    movsd   %xmm1, 904(%rsp)       /* F_L3 */
    movsd   784(%rsp), %xmm0       /* E */
    addsd   672(%rsp), %xmm0       /* E+p */
    mulsd   648(%rsp), %xmm0       /* *u */
    movsd   %xmm0, 912(%rsp)       /* F_L4 */

    /* F_R */
    movsd   848(%rsp), %xmm0       /* rho*u */
    movsd   %xmm0, 920(%rsp)
    movsd   704(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   728(%rsp), %xmm1
    movsd   %xmm1, 928(%rsp)
    movsd   704(%rsp), %xmm1
    mulsd   712(%rsp), %xmm1
    mulsd   696(%rsp), %xmm1
    movsd   %xmm1, 936(%rsp)
    movsd   704(%rsp), %xmm1
    mulsd   720(%rsp), %xmm1
    mulsd   696(%rsp), %xmm1
    movsd   %xmm1, 944(%rsp)
    movsd   792(%rsp), %xmm0
    addsd   728(%rsp), %xmm0
    mulsd   704(%rsp), %xmm0
    movsd   %xmm0, 952(%rsp)

    /* q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L)) */
    movsd   760(%rsp), %xmm0       /* S_R */
    subsd   704(%rsp), %xmm0       /* S_R - u_R */
    movsd   696(%rsp), %xmm1       /* rho_R */
    mulsd   %xmm0, %xmm1           /* rho_R * (S_R - u_R) */
    movsd   704(%rsp), %xmm2       /* u_R */
    mulsd   %xmm1, %xmm2           /* rho_R u_R (S_R - u_R) */

    movsd   752(%rsp), %xmm3       /* S_L */
    subsd   648(%rsp), %xmm3       /* S_L - u_L */
    movsd   640(%rsp), %xmm4       /* rho_L */
    mulsd   %xmm3, %xmm4           /* rho_L * (S_L - u_L) */
    movsd   648(%rsp), %xmm5       /* u_L */
    mulsd   %xmm4, %xmm5           /* rho_L u_L (S_L - u_L) */

    movsd   %xmm2, %xmm6           /* Num = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) */
    subsd   %xmm5, %xmm6
    movsd   672(%rsp), %xmm5       /* p_L */
    addsd   %xmm5, %xmm6
    movsd   728(%rsp), %xmm5       /* p_R */
    subsd   %xmm5, %xmm6           /* Num */

    movsd   %xmm1, %xmm7           /* Den = rho_R (S_R - u_R) - rho_L (S_L - u_L) */
    subsd   %xmm4, %xmm7

    divsd   %xmm7, %xmm6           /* q* in xmm6 */
    movsd   %xmm6, 960(%rsp)       /* qstar */

    /* p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L */
    movsd   %xmm6, %xmm0           /* q* */
    subsd   648(%rsp), %xmm0       /* q* - u_L */
    mulsd   %xmm4, %xmm0           /* rho_L * (S_L - u_L) * (q* - u_L) */
    addsd   672(%rsp), %xmm0       /* + p_L */
    movsd   %xmm0, 968(%rsp)       /* pstar */

    /* U*_L = (rho_L * N_L / D_L, ..., (E_L * N_L + p* q* - p_L u_L) / D_L) */
    /* N_L = S_L - u_L (in xmm3), D_L = S_L - q* (xmm3 - xmm6) */
    movsd   %xmm3, %xmm1           /* N_L */
    subsd   %xmm6, %xmm3           /* D_L */
    movsd   640(%rsp), %xmm0       /* rho_L */
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 976(%rsp)       /* U*_L0 */
    mulsd   %xmm6, %xmm0           /* * q* */
    movsd   %xmm0, 984(%rsp)       /* U*_L1 */
    movsd   640(%rsp), %xmm0
    mulsd   656(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 992(%rsp)       /* U*_L2 */
    movsd   640(%rsp), %xmm0
    mulsd   664(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 1000(%rsp)      /* U*_L3 */
    movsd   784(%rsp), %xmm0       /* E_L */
    mulsd   %xmm1, %xmm0           /* E_L * N_L */
    movsd   968(%rsp), %xmm1       /* p* */
    mulsd   960(%rsp), %xmm1       /* p* q* */
    addsd   %xmm1, %xmm0
    movsd   672(%rsp), %xmm1       /* p_L */
    mulsd   648(%rsp), %xmm1       /* p_L u_L */
    subsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 1008(%rsp)      /* U*_L4 */

    /* U*_R */
    movsd   760(%rsp), %xmm0       /* S_R */
    subsd   704(%rsp), %xmm0       /* N_R */
    movsd   %xmm0, %xmm1
    subsd   %xmm6, %xmm0           /* D_R = S_R - q* */
    movsd   696(%rsp), %xmm2       /* rho_R */
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1016(%rsp)      /* U*_R0 */
    mulsd   %xmm6, %xmm2
    movsd   %xmm2, 1024(%rsp)      /* U*_R1 */
    movsd   696(%rsp), %xmm2
    mulsd   712(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1032(%rsp)      /* U*_R2 */
    movsd   696(%rsp), %xmm2
    mulsd   720(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1040(%rsp)      /* U*_R3 */
    movsd   792(%rsp), %xmm2       /* E_R */
    mulsd   %xmm1, %xmm2
    movsd   968(%rsp), %xmm1
    mulsd   960(%rsp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   728(%rsp), %xmm1
    mulsd   704(%rsp), %xmm1
    subsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1048(%rsp)      /* U*_R4 */

    /* Flux F^R */
    /* Hybrid: if hybrid && H: if S_L > 0 -> F_L; elif S_L <=0 && S_R < 0 -> F_R; else -> (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    /* Exact: if S_L >= 0 -> F_L; elif S_L < 0 and q* >= 0 -> F_L + S_L (U*_L - U_L); elif S_L < 0, q* < 0, S_R >= 0 -> F_R + S_R (U*_R - U_R); else -> F_R */
    movl    -32(%rbp), %eax        /* hybrid */
    testl   %eax, %eax
    jz      .riemann_exact
    cmpl    $0, 1520(%rsp)         /* H (FIXED: was 560) */
    je      .riemann_exact

    /* Hybrid Riemann */
    movsd   752(%rsp), %xmm0       /* S_L */
    ucomisd 160(%r15), %xmm0       /* 0.0 */
    ja      .hyb_FL
    movsd   760(%rsp), %xmm0       /* S_R */
    ucomisd 160(%r15), %xmm0
    jb      .hyb_FR
    /* Else: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd   760(%rsp), %xmm1       /* S_R */
    movsd   752(%rsp), %xmm0       /* S_L */
    mulsd   %xmm1, %xmm0           /* S_R S_L */
    movsd   %xmm0, 1056(%rsp)      /* S_R S_L */
    movsd   760(%rsp), %xmm0       /* S_R */
    subsd   752(%rsp), %xmm0       /* S_R - S_L */
    movsd   %xmm0, 1064(%rsp)      /* denom */
    /* Compute for 5 components */
    xorl    %ecx, %ecx
.hyb_loop:
    /* F_L at 880+8*ecx, F_R at 920+8*ecx, U_R at 840+8*ecx, U_L at 800+8*ecx */
    movsd   880(%rsp,%rcx,8), %xmm0   /* F_L */
    mulsd   760(%rsp), %xmm0          /* S_R * F_L */
    movsd   920(%rsp,%rcx,8), %xmm1   /* F_R */
    mulsd   752(%rsp), %xmm1          /* S_L * F_R */
    subsd   %xmm1, %xmm0              /* S_R F_L - S_L F_R */
    movsd   840(%rsp,%rcx,8), %xmm1   /* U_R */
    subsd   800(%rsp,%rcx,8), %xmm1   /* U_R - U_L */
    mulsd   1056(%rsp), %xmm1         /* S_R S_L (U_R - U_L) */
    addsd   %xmm1, %xmm0
    divsd   1064(%rsp), %xmm0
    movsd   %xmm0, 600(%rsp,%rcx,8)   /* Store F^R */
    incl    %ecx
    cmpl    $5, %ecx
    jne     .hyb_loop
    jmp     .viscosity_step

.hyb_FL:
    /* Copy F_L to F^R */
    movq    880(%rsp), %rax
    movq    %rax, 600(%rsp)
    movq    888(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    896(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    904(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    912(%rsp), %rax
    movq    %rax, 632(%rsp)
    jmp     .viscosity_step

.hyb_FR:
    movq    920(%rsp), %rax
    movq    %rax, 600(%rsp)
    movq    928(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    936(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    944(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    952(%rsp), %rax
    movq    %rax, 632(%rsp)
    jmp     .viscosity_step

.riemann_exact:
    movsd   752(%rsp), %xmm0       /* S_L */
    ucomisd 160(%r15), %xmm0
    jae     .ex_FL                 /* S_L >= 0 */
    movsd   960(%rsp), %xmm0       /* q* */
    ucomisd 160(%r15), %xmm0
    jae     .ex_FL_SL              /* q* >= 0 */
    movsd   760(%rsp), %xmm0       /* S_R */
    ucomisd 160(%r15), %xmm0
    jae     .ex_FR_SR              /* S_R >= 0 */
    /* Else F_R */
    movq    920(%rsp), %rax
    movq    %rax, 600(%rsp)
    movq    928(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    936(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    944(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    952(%rsp), %rax
    movq    %rax, 632(%rsp)
    jmp     .viscosity_step

.ex_FL:
    movq    880(%rsp), %rax
    movq    %rax, 600(%rsp)
    movq    888(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    896(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    904(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    912(%rsp), %rax
    movq    %rax, 632(%rsp)
    jmp     .viscosity_step

.ex_FL_SL:
    /* F_L + S_L (U*_L - U_L) */
    movsd   752(%rsp), %xmm0       /* S_L */
    xorl    %ecx, %ecx
.ex_loop1:
    movsd   976(%rsp,%rcx,8), %xmm1   /* U*_L */
    subsd   800(%rsp,%rcx,8), %xmm1   /* U*_L - U_L */
    mulsd   %xmm0, %xmm1
    addsd   880(%rsp,%rcx,8), %xmm1   /* + F_L */
    movsd   %xmm1, 600(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     .ex_loop1
    jmp     .viscosity_step

.ex_FR_SR:
    /* F_R + S_R (U*_R - U_R) */
    movsd   760(%rsp), %xmm0       /* S_R */
    xorl    %ecx, %ecx
.ex_loop2:
    movsd   1016(%rsp,%rcx,8), %xmm1  /* U*_R */
    subsd   840(%rsp,%rcx,8), %xmm1   /* U*_R - U_R */
    mulsd   %xmm0, %xmm1
    addsd   920(%rsp,%rcx,8), %xmm1   /* + F_R */
    movsd   %xmm1, 600(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     .ex_loop2
    jmp     .viscosity_step

.viscosity_step:
    /* Artificial viscosity: nu = C_v * max(u_A - u_B, 0) */
    /* u_A from unreconstructed cell A (window index 2, var 1 at offset 120) */
    /* u_B from window index 3, var 1 at offset 176 */
    movsd   120(%rsp), %xmm0       /* u_A */
    movsd   176(%rsp), %xmm1       /* u_B */
    subsd   %xmm1, %xmm0           /* u_A - u_B */
    maxsd   160(%r15), %xmm0       /* max(0, ...) */
    mulsd   -72(%rbp), %xmm0       /* * cvisc */
    movsd   %xmm0, 1072(%rsp)      /* nu */

    /* W_A = (rho_A, rho_A*u_A, E_v_A) from unreconstructed cell A (window idx 2) */
    /* Cell A base 112: rho=112, u=120, v=128, w=136, p=144, gamma=152, eps=160 */
    movsd   112(%rsp), %xmm0       /* rho_A */
    movsd   %xmm0, 1080(%rsp)      /* W_A0 */
    movsd   120(%rsp), %xmm1       /* u_A */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 1088(%rsp)      /* W_A1 */
    /* E_v_A = 0.5*rho*(u^2+v^2+w^2) + eps */
    movsd   %xmm1, %xmm2           /* rho*u */
    mulsd   120(%rsp), %xmm2       /* rho*u^2 */
    movsd   128(%rsp), %xmm3       /* v_A */
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3           /* rho*v^2 */
    addsd   %xmm3, %xmm2
    movsd   136(%rsp), %xmm3       /* w_A */
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   144(%r15), %xmm2       /* 0.5 (FIXED: was 160) */
    addsd   160(%rsp), %xmm2       /* + eps_A (offset 48 from 112 = 160) */
    movsd   %xmm2, 1096(%rsp)      /* W_A2 */

    /* W_B (cell B idx 3 base 168) */
    movsd   168(%rsp), %xmm0       /* rho_B */
    movsd   %xmm0, 1104(%rsp)      /* W_B0 */
    movsd   176(%rsp), %xmm1       /* u_B */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 1112(%rsp)      /* W_B1 */
    movsd   %xmm1, %xmm2
    mulsd   176(%rsp), %xmm2
    movsd   184(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movsd   192(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   144(%r15), %xmm2       /* 0.5 (FIXED: was 160) */
    addsd   216(%rsp), %xmm2       /* eps_B (168+48=216) */
    movsd   %xmm2, 1120(%rsp)      /* W_B2 */

    /* F^v = F^R + nu * (W_A - W_B) for components 0,1,4 (mass, x-mom, energy). */
    movsd   1072(%rsp), %xmm0      /* nu */
    /* Mass (0) */
    movsd   1080(%rsp), %xmm1      /* W_A0 */
    subsd   1104(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   600(%rsp), %xmm1
    movsd   %xmm1, 600(%rsp)
    /* x-Momentum (1) */
    movsd   1088(%rsp), %xmm1
    subsd   1112(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   608(%rsp), %xmm1
    movsd   %xmm1, 608(%rsp)
    /* Energy (4) */
    movsd   1096(%rsp), %xmm1
    subsd   1120(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   632(%rsp), %xmm1
    movsd   %xmm1, 632(%rsp)

    /* ---- Store Flux ---- */
    /* flux[5*f + v] = F^v[v] */
    movq    -40(%rbp), %rax        /* flux base */
    movq    %rdi, %rcx             /* f */
    imulq   $40, %rcx              /* 5*8 = 40 bytes per face */
    addq    %rax, %rcx             /* dest */
    movq    600(%rsp), %rdx
    movq    %rdx, (%rcx)
    movq    608(%rsp), %rdx
    movq    %rdx, 8(%rcx)
    movq    616(%rsp), %rdx
    movq    %rdx, 16(%rcx)
    movq    624(%rsp), %rdx
    movq    %rdx, 24(%rcx)
    movq    632(%rsp), %rdx
    movq    %rdx, 32(%rcx)

    /* Next face */
    incq    %rdi
    cmpq    %r10, %rdi
    jle     .loop_face

    /* Epilogue */
    leave
    ret

.size ni_faceflux, .-ni_faceflux
