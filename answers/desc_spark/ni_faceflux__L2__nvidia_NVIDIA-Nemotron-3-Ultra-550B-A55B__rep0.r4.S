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
    subq    $2048, %rsp            /* Stack frame (2KB, 16-byte aligned) */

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
    movq    %rdi, %rax
    imulq   $56, %rax
    addq    %r11, %rax             /* %rax = q + 56*f */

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
    movsd   32(%rsp), %xmm0        /* p_Am2 */
    movsd   88(%rsp), %xmm1        /* p_Am1 */
    movsd   200(%rsp), %xmm2       /* p_Ap1 */
    movsd   256(%rsp), %xmm3       /* p_Ap2 */
    movsd   120(%rsp), %xmm4       /* u_A */
    movsd   176(%rsp), %xmm5       /* u_Ap1 */
    movsd   152(%rsp), %xmm6       /* gamma_A */
    movsd   144(%rsp), %xmm7       /* p_A */

    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, 352(%rsp)       /* Delta_p_A */

    movsd   %xmm0, %xmm1
    movsd   %xmm3, %xmm0
    subsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   112(%r15), %xmm1       /* eta */
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 360(%rsp)       /* denom_A */

    divsd   %xmm0, %xmm2
    movsd   %xmm2, 368(%rsp)       /* b_A */

    mulsd   %xmm7, %xmm6
    movsd   352(%rsp), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 376(%rsp)       /* Z_A */

    movsd   120(%r15), %xmm0       /* 0.85 */
    subsd   %xmm2, %xmm0
    movsd   200(%r15), %xmm1       /* 0.1 */
    divsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 384(%rsp)       /* a_A */

    ucomisd %xmm5, %xmm4
    ja      .fA_eq_1
    movsd   128(%r15), %xmm0       /* 0.75 */
    subsd   376(%rsp), %xmm0
    movsd   208(%r15), %xmm1       /* 0.5 */
    divsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1       /* 1.0 */
    minsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1       /* 0.0 */
    maxsd   %xmm1, %xmm0
    maxsd   384(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)       /* f_A */
    jmp     .fA_done
.fA_eq_1:
    movsd   152(%r15), %xmm0
    movsd   %xmm0, 392(%rsp)
.fA_done:

    /* ---- Compute f_B (cell B = window index 3) ---- */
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
    movsd   112(%r15), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 408(%rsp)       /* denom_B */

    divsd   %xmm0, %xmm2
    movsd   %xmm2, 416(%rsp)       /* b_B */

    mulsd   %xmm7, %xmm6
    movsd   400(%rsp), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, 424(%rsp)       /* Z_B */

    movsd   120(%r15), %xmm0
    subsd   %xmm2, %xmm0
    movsd   200(%r15), %xmm1
    divsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 432(%rsp)       /* a_B */

    ucomisd %xmm5, %xmm4
    ja      .fB_eq_1
    movsd   128(%r15), %xmm0
    subsd   424(%rsp), %xmm0
    movsd   208(%r15), %xmm1
    divsd   %xmm1, %xmm0
    movsd   152(%r15), %xmm1
    minsd   %xmm1, %xmm0
    movsd   160(%r15), %xmm1
    maxsd   %xmm1, %xmm0
    maxsd   432(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)       /* f_B */
    jmp     .fB_done
.fB_eq_1:
    movsd   152(%r15), %xmm0
    movsd   %xmm0, 440(%rsp)
.fB_done:

    /* ---- Reconstruction Loop over v = 0..6 ---- */
    /* Qplus_A at 448(%rsp) (7 doubles), Qminus_B at 504(%rsp) */
    xorl    %ecx, %ecx             /* v = 0 */
.recon_loop:
    /* Load q0..q5 for this variable v into temps at 560(%rsp) (6 doubles = 48 bytes) */
    leaq    (%rsp,%rcx,8), %rax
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

    /* --- Reconstruct for Cell A (center q3 at 584) --- */
    movsd   568(%rsp), %xmm0       /* qm2 */
    movsd   576(%rsp), %xmm1       /* qm1 */
    movsd   584(%rsp), %xmm2       /* q0 */
    movsd   592(%rsp), %xmm3       /* q1 */
    movsd   600(%rsp), %xmm4       /* q2 */
    movsd   392(%rsp), %xmm5       /* f_A */

    /* P1 = 1/3 qm2 - 7/6 qm1 + 11/6 q0 */
    movsd   (%r15), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   8(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   16(%r15), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6           /* P1 in xmm6 */

    /* P2 = -1/6 qm1 + 5/6 q0 + 1/3 q1 */
    movsd   24(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    xorpd   176(%r15), %xmm7
    movsd   32(%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   (%r15), %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7           /* P2 in xmm7 */

    /* P3 = 1/3 q0 + 5/6 q1 - 1/6 q2 */
    movsd   (%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   32(%r15), %xmm9
    mulsd   %xmm3, %xmm9
    movsd   24(%r15), %xmm10
    mulsd   %xmm4, %xmm10
    xorpd   176(%r15), %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8          /* P3 in xmm8 */

    /* M1 = -1/6 qm2 + 5/6 qm1 + 1/3 q0 */
    movsd   24(%r15), %xmm9
    mulsd   %xmm0, %xmm9
    xorpd   176(%r15), %xmm9
    movsd   32(%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   (%r15), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9          /* M1 in xmm9 */

    /* M2 = 1/3 qm1 + 5/6 q0 - 1/6 q1 */
    movsd   (%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   32(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   24(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   176(%r15), %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10         /* M2 in xmm10 */

    /* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
    movsd   16(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   8(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   168(%r15), %xmm12
    movsd   (%r15), %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11         /* M3 in xmm11 */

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
    addsd   %xmm13, %xmm12         /* Beta1 in xmm12 */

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
    addsd   %xmm14, %xmm13         /* Beta2 in xmm13 */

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
    addsd   %xmm15, %xmm14         /* Beta3 in xmm14 */

    /* tau5 = |Beta1 - Beta3| */
    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    sqrtsd  %xmm15, %xmm15

    /* Alpha Plus (g+ = 0.1, 0.6, 0.3) */
    movsd   104(%r15), %xmm0       /* eps_weno */
    movsd   %xmm12, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm2
    divsd   %xmm1, %xmm2
    addsd   152(%r15), %xmm2
    movsd   56(%r15), %xmm1
    mulsd   %xmm1, %xmm2           /* a1+ */

    movsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm3
    divsd   %xmm1, %xmm3
    addsd   152(%r15), %xmm3
    movsd   64(%r15), %xmm1
    mulsd   %xmm1, %xmm3           /* a2+ */

    movsd   %xmm14, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm4
    divsd   %xmm1, %xmm4
    addsd   152(%r15), %xmm4
    movsd   72(%r15), %xmm1
    mulsd   %xmm1, %xmm4           /* a3+ */

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2           /* sum in xmm2 */

    divsd   %xmm2, %xmm3           /* o2+ */
    divsd   %xmm2, %xmm4           /* o3+ */
    movsd   %xmm2, %xmm0
    divsd   %xmm0, %xmm2           /* o1+ */

    mulsd   %xmm6, %xmm2
    mulsd   %xmm7, %xmm3
    mulsd   %xmm8, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   %xmm5, %xmm2
    movsd   152(%r15), %xmm3
    subsd   %xmm5, %xmm3
    movsd   584(%rsp), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm2

    leaq    448(%rsp,%rcx,8), %rax
    movsd   %xmm2, (%rax)

    /* --- Cell B Minus Reconstruction (center q4 at 592) --- */
    movsd   568(%rsp), %xmm0       /* qm2 */
    movsd   576(%rsp), %xmm1       /* qm1 */
    movsd   584(%rsp), %xmm2       /* q0 */
    movsd   592(%rsp), %xmm3       /* q1 */
    movsd   600(%rsp), %xmm4       /* q2 */
    movsd   440(%rsp), %xmm5       /* f_B */

    movsd   (%r15), %xmm6
    mulsd   %xmm0, %xmm6
    movsd   8(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   16(%r15), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6

    movsd   24(%r15), %xmm7
    mulsd   %xmm1, %xmm7
    xorpd   176(%r15), %xmm7
    movsd   32(%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   (%r15), %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7

    movsd   (%r15), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   32(%r15), %xmm9
    mulsd   %xmm3, %xmm9
    movsd   24(%r15), %xmm10
    mulsd   %xmm4, %xmm10
    xorpd   176(%r15), %xmm10
    addsd   %xmm9, %xmm8
    addsd   %xmm10, %xmm8

    movsd   24(%r15), %xmm9
    mulsd   %xmm0, %xmm9
    xorpd   176(%r15), %xmm9
    movsd   32(%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   (%r15), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm10, %xmm9
    addsd   %xmm11, %xmm9

    movsd   (%r15), %xmm10
    mulsd   %xmm1, %xmm10
    movsd   32(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   24(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   176(%r15), %xmm12
    addsd   %xmm11, %xmm10
    addsd   %xmm12, %xmm10

    movsd   16(%r15), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   8(%r15), %xmm12
    mulsd   %xmm3, %xmm12
    xorpd   168(%r15), %xmm12
    movsd   (%r15), %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11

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
    addsd   %xmm13, %xmm12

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
    addsd   %xmm14, %xmm13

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
    addsd   %xmm15, %xmm14

    movsd   %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    sqrtsd  %xmm15, %xmm15

    /* Alpha Minus (g- = 0.3, 0.6, 0.1) */
    movsd   104(%r15), %xmm0
    movsd   %xmm12, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm2
    divsd   %xmm1, %xmm2
    addsd   152(%r15), %xmm2
    movsd   80(%r15), %xmm1
    mulsd   %xmm1, %xmm2

    movsd   %xmm13, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm3
    divsd   %xmm1, %xmm3
    addsd   152(%r15), %xmm3
    movsd   88(%r15), %xmm1
    mulsd   %xmm1, %xmm3

    movsd   %xmm14, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm15, %xmm4
    divsd   %xmm1, %xmm4
    addsd   152(%r15), %xmm4
    movsd   96(%r15), %xmm1
    mulsd   %xmm1, %xmm4

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2

    divsd   %xmm2, %xmm3
    divsd   %xmm2, %xmm4
    movsd   %xmm2, %xmm0
    divsd   %xmm0, %xmm2

    mulsd   %xmm9, %xmm2
    mulsd   %xmm10, %xmm3
    mulsd   %xmm11, %xmm4
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    mulsd   %xmm5, %xmm2
    movsd   152(%r15), %xmm3
    subsd   %xmm5, %xmm3
    movsd   592(%rsp), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm2

    leaq    504(%rsp,%rcx,8), %rax
    movsd   %xmm2, (%rax)

    incl    %ecx
    cmpl    $7, %ecx
    jne     .recon_loop

    /* ---- Face States ---- */
    movsd   448(%rsp), %xmm0       /* rho_L */
    movsd   456(%rsp), %xmm1       /* u_L */
    movsd   464(%rsp), %xmm2       /* v_L */
    movsd   472(%rsp), %xmm3       /* w_L */
    movsd   480(%rsp), %xmm4       /* p_L */
    movsd   488(%rsp), %xmm5       /* gamma_L */
    movsd   496(%rsp), %xmm6       /* eps_L */
    movsd   504(%rsp), %xmm7       /* rho_R */
    movsd   512(%rsp), %xmm8       /* u_R */
    movsd   520(%rsp), %xmm9       /* v_R */
    movsd   528(%rsp), %xmm10      /* w_R */
    movsd   536(%rsp), %xmm11      /* p_R */
    movsd   544(%rsp), %xmm12      /* gamma_R */
    movsd   552(%rsp), %xmm13      /* eps_R */

    movsd   -56(%rbp), %xmm14      /* smalldens */
    movsd   -64(%rbp), %xmm15      /* smallpres */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    maxsd   %xmm15, %xmm4
    maxsd   %xmm15, %xmm11

    movq    336(%rsp), %rax
    movq    344(%rsp), %rdx
    orq     %rdx, %rax
    testq   %rax, %rax
    setne   %al
    movzbl  %al, %eax
    movl    %eax, 1536(%rsp)       /* H flag */

    /* ---- Riemann Solve ---- */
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
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 608(%rsp)       /* F0 */
    movsd   %xmm0, 616(%rsp)       /* F1 */
    movsd   %xmm0, 624(%rsp)       /* F2 */
    movsd   %xmm0, 632(%rsp)       /* F3 */
    movsd   %xmm0, 640(%rsp)       /* F4 */
    jmp     .viscosity_step

.riemann_normal:
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14
    movsd   %xmm12, %xmm15
    mulsd   %xmm11, %xmm15
    divsd   %xmm7, %xmm15
    sqrtsd  %xmm15, %xmm15

    movsd   %xmm1, %xmm2
    subsd   %xmm14, %xmm2
    movsd   %xmm8, %xmm3
    subsd   %xmm15, %xmm3
    minsd   %xmm3, %xmm2           /* S_L */

    movsd   %xmm1, %xmm3
    addsd   %xmm14, %xmm3
    movsd   %xmm8, %xmm14
    addsd   %xmm15, %xmm14
    maxsd   %xmm14, %xmm3          /* S_R */

    /* Spill to stack (648 onwards) */
    movsd   %xmm0, 648(%rsp)       /* rho_L */
    movsd   %xmm1, 656(%rsp)       /* u_L */
    movsd   %xmm2, 664(%rsp)       /* v_L */
    movsd   %xmm3, 672(%rsp)       /* w_L */
    movsd   %xmm4, 680(%rsp)       /* p_L */
    movsd   %xmm5, 688(%rsp)       /* gamma_L */
    movsd   %xmm6, 696(%rsp)       /* eps_L */
    movsd   %xmm7, 704(%rsp)       /* rho_R */
    movsd   %xmm8, 712(%rsp)       /* u_R */
    movsd   %xmm9, 720(%rsp)       /* v_R */
    movsd   %xmm10, 728(%rsp)      /* w_R */
    movsd   %xmm11, 736(%rsp)      /* p_R */
    movsd   %xmm12, 744(%rsp)      /* gamma_R */
    movsd   %xmm13, 752(%rsp)      /* eps_R */
    movsd   %xmm2, 760(%rsp)       /* S_L */
    movsd   %xmm3, 768(%rsp)       /* S_R */

    /* Recompute c_L, c_R */
    movsd   688(%rsp), %xmm0
    mulsd   680(%rsp), %xmm0
    divsd   648(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   744(%rsp), %xmm1
    mulsd   736(%rsp), %xmm1
    divsd   704(%rsp), %xmm1
    sqrtsd  %xmm1, %xmm1
    movsd   %xmm0, 776(%rsp)       /* c_L */
    movsd   %xmm1, 784(%rsp)       /* c_R */

    /* E_L */
    movsd   656(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   664(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   672(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   648(%rsp), %xmm0
    mulsd   144(%r15), %xmm0       /* 0.5 */
    addsd   696(%rsp), %xmm0
    movsd   %xmm0, 792(%rsp)       /* E_L */

    /* E_R */
    movsd   712(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   720(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   728(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   704(%rsp), %xmm0
    mulsd   144(%r15), %xmm0
    addsd   752(%rsp), %xmm0
    movsd   %xmm0, 800(%rsp)       /* E_R */

    /* U_L */
    movsd   648(%rsp), %xmm0
    movsd   %xmm0, 808(%rsp)
    mulsd   656(%rsp), %xmm0
    movsd   %xmm0, 816(%rsp)
    movsd   648(%rsp), %xmm0
    mulsd   664(%rsp), %xmm0
    movsd   %xmm0, 824(%rsp)
    movsd   648(%rsp), %xmm0
    mulsd   672(%rsp), %xmm0
    movsd   %xmm0, 832(%rsp)
    movsd   792(%rsp), %xmm0
    movsd   %xmm0, 840(%rsp)

    /* U_R */
    movsd   704(%rsp), %xmm0
    movsd   %xmm0, 848(%rsp)
    mulsd   712(%rsp), %xmm0
    movsd   %xmm0, 856(%rsp)
    movsd   704(%rsp), %xmm0
    mulsd   720(%rsp), %xmm0
    movsd   %xmm0, 864(%rsp)
    movsd   704(%rsp), %xmm0
    mulsd   728(%rsp), %xmm0
    movsd   %xmm0, 872(%rsp)
    movsd   800(%rsp), %xmm0
    movsd   %xmm0, 880(%rsp)

    /* F_L */
    movsd   816(%rsp), %xmm0
    movsd   %xmm0, 888(%rsp)
    movsd   656(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   680(%rsp), %xmm1
    movsd   %xmm1, 896(%rsp)
    movsd   656(%rsp), %xmm1
    mulsd   664(%rsp), %xmm1
    mulsd   648(%rsp), %xmm1
    movsd   %xmm1, 904(%rsp)
    movsd   656(%rsp), %xmm1
    mulsd   672(%rsp), %xmm1
    mulsd   648(%rsp), %xmm1
    movsd   %xmm1, 912(%rsp)
    movsd   792(%rsp), %xmm0
    addsd   680(%rsp), %xmm0
    mulsd   656(%rsp), %xmm0
    movsd   %xmm0, 920(%rsp)

    /* F_R */
    movsd   856(%rsp), %xmm0
    movsd   %xmm0, 928(%rsp)
    movsd   712(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   736(%rsp), %xmm1
    movsd   %xmm1, 936(%rsp)
    movsd   712(%rsp), %xmm1
    mulsd   720(%rsp), %xmm1
    mulsd   704(%rsp), %xmm1
    movsd   %xmm1, 944(%rsp)
    movsd   712(%rsp), %xmm1
    mulsd   728(%rsp), %xmm1
    mulsd   704(%rsp), %xmm1
    movsd   %xmm1, 952(%rsp)
    movsd   800(%rsp), %xmm0
    addsd   736(%rsp), %xmm0
    mulsd   712(%rsp), %xmm0
    movsd   %xmm0, 960(%rsp)

    /* q* */
    movsd   768(%rsp), %xmm0
    subsd   712(%rsp), %xmm0
    movsd   704(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   712(%rsp), %xmm2
    mulsd   %xmm1, %xmm2

    movsd   760(%rsp), %xmm3
    subsd   656(%rsp), %xmm3
    movsd   648(%rsp), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   656(%rsp), %xmm5
    mulsd   %xmm4, %xmm5

    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    movsd   680(%rsp), %xmm5
    addsd   %xmm5, %xmm6
    movsd   736(%rsp), %xmm5
    subsd   %xmm5, %xmm6

    movsd   %xmm1, %xmm7
    subsd   %xmm4, %xmm7

    divsd   %xmm7, %xmm6
    movsd   %xmm6, 968(%rsp)       /* qstar */

    /* p* */
    movsd   %xmm6, %xmm0
    subsd   656(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   680(%rsp), %xmm0
    movsd   %xmm0, 976(%rsp)       /* pstar */

    /* U*_L */
    movsd   %xmm3, %xmm1           /* N_L */
    subsd   %xmm6, %xmm3           /* D_L */
    movsd   648(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 984(%rsp)
    mulsd   %xmm6, %xmm0
    movsd   %xmm0, 992(%rsp)
    movsd   648(%rsp), %xmm0
    mulsd   664(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 1000(%rsp)
    movsd   648(%rsp), %xmm0
    mulsd   672(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 1008(%rsp)
    movsd   792(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   976(%rsp), %xmm1
    mulsd   968(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   680(%rsp), %xmm1
    mulsd   656(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, 1016(%rsp)

    /* U*_R */
    movsd   768(%rsp), %xmm0
    subsd   712(%rsp), %xmm0
    movsd   %xmm0, %xmm1
    subsd   %xmm6, %xmm0
    movsd   704(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1024(%rsp)
    mulsd   %xmm6, %xmm2
    movsd   %xmm2, 1032(%rsp)
    movsd   704(%rsp), %xmm2
    mulsd   720(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1040(%rsp)
    movsd   704(%rsp), %xmm2
    mulsd   728(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1048(%rsp)
    movsd   800(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   976(%rsp), %xmm1
    mulsd   968(%rsp), %xmm1
    addsd   %xmm1, %xmm2
    movsd   736(%rsp), %xmm1
    mulsd   712(%rsp), %xmm1
    subsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 1056(%rsp)

    /* Flux selection */
    movl    -32(%rbp), %eax
    testl   %eax, %eax
    jz      .riemann_exact
    cmpl    $0, 1536(%rsp)
    je      .riemann_exact

    /* Hybrid Riemann */
    movsd   760(%rsp), %xmm0
    ucomisd 160(%r15), %xmm0
    ja      .hyb_FL
    movsd   768(%rsp), %xmm0
    ucomisd 160(%r15), %xmm0
    jb      .hyb_FR
    movsd   768(%rsp), %xmm1
    movsd   760(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 1064(%rsp)
    movsd   768(%rsp), %xmm0
    subsd   760(%rsp), %xmm0
    movsd   %xmm0, 1072(%rsp)
    xorl    %ecx, %ecx
.hyb_loop:
    movsd   888(%rsp,%rcx,8), %xmm0
    mulsd   768(%rsp), %xmm0
    movsd   928(%rsp,%rcx,8), %xmm1
    mulsd   760(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   848(%rsp,%rcx,8), %xmm1
    subsd   808(%rsp,%rcx,8), %xmm1
    mulsd   1064(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    divsd   1072(%rsp), %xmm0
    movsd   %xmm0, 608(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     .hyb_loop
    jmp     .viscosity_step

.hyb_FL:
    movq    888(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    896(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    904(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    912(%rsp), %rax
    movq    %rax, 632(%rsp)
    movq    920(%rsp), %rax
    movq    %rax, 640(%rsp)
    jmp     .viscosity_step

.hyb_FR:
    movq    928(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    936(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    944(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    952(%rsp), %rax
    movq    %rax, 632(%rsp)
    movq    960(%rsp), %rax
    movq    %rax, 640(%rsp)
    jmp     .viscosity_step

.riemann_exact:
    movsd   760(%rsp), %xmm0
    ucomisd 160(%r15), %xmm0
    jae     .ex_FL
    movsd   968(%rsp), %xmm0
    ucomisd 160(%r15), %xmm0
    jae     .ex_FL_SL
    movsd   768(%rsp), %xmm0
    ucomisd 160(%r15), %xmm0
    jae     .ex_FR_SR
    movq    928(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    936(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    944(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    952(%rsp), %rax
    movq    %rax, 632(%rsp)
    movq    960(%rsp), %rax
    movq    %rax, 640(%rsp)
    jmp     .viscosity_step

.ex_FL:
    movq    888(%rsp), %rax
    movq    %rax, 608(%rsp)
    movq    896(%rsp), %rax
    movq    %rax, 616(%rsp)
    movq    904(%rsp), %rax
    movq    %rax, 624(%rsp)
    movq    912(%rsp), %rax
    movq    %rax, 632(%rsp)
    movq    920(%rsp), %rax
    movq    %rax, 640(%rsp)
    jmp     .viscosity_step

.ex_FL_SL:
    movsd   760(%rsp), %xmm0
    xorl    %ecx, %ecx
.ex_loop1:
    movsd   984(%rsp,%rcx,8), %xmm1
    subsd   808(%rsp,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   888(%rsp,%rcx,8), %xmm1
    movsd   %xmm1, 608(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     .ex_loop1
    jmp     .viscosity_step

.ex_FR_SR:
    movsd   768(%rsp), %xmm0
    xorl    %ecx, %ecx
.ex_loop2:
    movsd   1024(%rsp,%rcx,8), %xmm1
    subsd   848(%rsp,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   928(%rsp,%rcx,8), %xmm1
    movsd   %xmm1, 608(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     .ex_loop2

.viscosity_step:
    /* Artificial viscosity */
    movsd   120(%rsp), %xmm0
    movsd   176(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    maxsd   160(%r15), %xmm0
    mulsd   -72(%rbp), %xmm0
    movsd   %xmm0, 1080(%rsp)      /* nu */

    /* W_A */
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 1088(%rsp)
    movsd   120(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 1096(%rsp)
    movsd   %xmm1, %xmm2
    mulsd   120(%rsp), %xmm2
    movsd   128(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movsd   136(%rsp), %xmm3
    mulsd   %xmm3, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   144(%r15), %xmm2
    addsd   160(%rsp), %xmm2
    movsd   %xmm2, 1104(%rsp)

    /* W_B */
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 1112(%rsp)
    movsd   176(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 1120(%rsp)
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
    mulsd   144(%r15), %xmm2
    addsd   216(%rsp), %xmm2
    movsd   %xmm2, 1128(%rsp)

    /* F^v = F^R + nu*(W_A - W_B) for components 0,1,4 */
    movsd   1080(%rsp), %xmm0
    movsd   1088(%rsp), %xmm1
    subsd   1112(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   608(%rsp), %xmm1
    movsd   %xmm1, 608(%rsp)

    movsd   1096(%rsp), %xmm1
    subsd   1120(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   616(%rsp), %xmm1
    movsd   %xmm1, 616(%rsp)

    movsd   1104(%rsp), %xmm1
    subsd   1128(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   640(%rsp), %xmm1
    movsd   %xmm1, 640(%rsp)

    /* ---- Store Flux ---- */
    movq    -40(%rbp), %rax
    movq    %rdi, %rcx
    imulq   $40, %rcx
    addq    %rax, %rcx
    movq    608(%rsp), %rdx
    movq    %rdx, (%rcx)
    movq    616(%rsp), %rdx
    movq    %rdx, 8(%rcx)
    movq    624(%rsp), %rdx
    movq    %rdx, 16(%rcx)
    movq    632(%rsp), %rdx
    movq    %rdx, 24(%rcx)
    movq    640(%rsp), %rdx
    movq    %rdx, 32(%rcx)

    incq    %rdi
    cmpq    %r10, %rdi
    jle     .loop_face

    leave
    ret

.size ni_faceflux, .-ni_faceflux
