.section .rodata
.align 16
/* Constants for flattening */
eta:        .double 1e-99
c0_85:      .double 0.85
c0_75:      .double 0.75
c0_25:      .double 0.25
c1:         .double 1.0
c0:         .double 0.0
/* Reconstruction coefficients */
coeff_1_3:  .double 0.3333333333333333
coeff_7_6:  .double 1.1666666666666667
coeff_11_6: .double 1.8333333333333333
coeff_1_6:  .double 0.16666666666666666
coeff_5_6:  .double 0.8333333333333333
coeff_13_12:.double 1.0833333333333333
coeff_1_4:  .double 0.25
c3:         .double 3.0
c4:         .double 4.0
/* g+ and g- weights */
gplus:      .double 0.1, 0.6, 0.3
gminus:     .double 0.3, 0.6, 0.1
/* small constant for WENO denominator */
eps_weno:   .double 1e-36
/* half */
chalf:      .double 0.5
/* 0.10 and 0.50 */
c0_10:      .double 0.10
c0_50:      .double 0.50
/* absolute value mask */
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8192, %rsp          /* allocate stack space for temporaries */

    /* Save arguments */
    movq    %rdi, %r15           /* n */
    movq    %rsi, %r13           /* q */
    movq    %rdx, %r14           /* shock */
    movq    %rcx, %rbx           /* hybrid (0/1) */
    movq    %r8, %r12            /* flux */
    movsd   %xmm0, -80(%rbp)     /* tiny */
    movsd   %xmm1, -88(%rbp)     /* smalldens */
    movsd   %xmm2, -96(%rbp)     /* smallpres */
    movsd   %xmm3, -104(%rbp)    /* cvisc */

    /* Main loop over faces f = 0 .. n */
    xorl    %edi, %edi           /* f = 0 */
.Lface_loop:
    cmpq    %r15, %rdi
    jg      .Lface_done

    /* ---------------------------------------------------------
     * Load 8 cells (f-4 .. f+3) from q into stack
     * Each cell: 7 doubles (rho, u, v, w, p, gamma, eps) = 56 bytes
     * Base pointer: q + 56*f
     * --------------------------------------------------------- */
    movq    %rdi, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax           /* %rax = &q[56*f] */
    leaq    -512(%rbp), %rdx     /* destination: CELL_DATA (56 doubles = 448 bytes) */
    movl    $28, %ecx            /* 56 doubles / 2 per movupd */
.Lload_cells:
    movupd  (%rax), %xmm0
    movupd  %xmm0, (%rdx)
    addq    $16, %rax
    addq    $16, %rdx
    decl    %ecx
    jne     .Lload_cells

    /* ---------------------------------------------------------
     * Compute f_tilde for j = f-2, f-1, f, f+1 (cell indices 2,3,4,5 in loaded array)
     * Offsets within a cell: rho=0, u=8, v=16, w=24, p=32, gamma=40, eps=48
     * Cell k starts at -512(%rbp) + 56*k
     * We'll compute each f_tilde and store in F_TILDE array (4 doubles at -1600(%rbp))
     * --------------------------------------------------------- */
    leaq    -512(%rbp), %rax

    /* ---- j = f-2 (cell index 2) ---- */
    /* p_{j-2}=cell0 p, p_{j-1}=cell1 p, p_j=cell2 p, p_{j+1}=cell3 p, p_{j+2}=cell4 p */
    /* gamma_j = cell2 gamma */
    /* u_{j-1} = cell1 u, u_{j+1} = cell3 u */
    movsd   32(%rax), %xmm0          /* p0 */
    movsd   88(%rax), %xmm1          /* p1 */
    movsd   144(%rax), %xmm2         /* p2 */
    movsd   200(%rax), %xmm3         /* p3 */
    movsd   256(%rax), %xmm4         /* p4 */
    movsd   152(%rax), %xmm5         /* gamma2 */
    movsd   96(%rax), %xmm6          /* u1 */
    movsd   208(%rax), %xmm7         /* u3 */

    /* Delta_p = |p3 - p1| */
    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   abs_mask(%rip), %xmm8

    /* denom = max(eta, |p4 - p0|) */
    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    andpd   abs_mask(%rip), %xmm9
    movsd   eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9

    /* b = Delta_p / denom */
    divsd   %xmm9, %xmm8

    /* Z = Delta_p / (gamma * p2) */
    mulsd   %xmm5, %xmm2
    movsd   %xmm8, %xmm9
    divsd   %xmm2, %xmm9

    /* a = max(0, min(1, (0.85 - b) / 0.10)) */
    movsd   c0_85(%rip), %xmm10
    subsd   %xmm8, %xmm10
    divsd   c0_10(%rip), %xmm10
    maxsd   c0(%rip), %xmm10
    minsd   c1(%rip), %xmm10

    /* f_tilde_candidate = max(a, min(1, (0.75 - Z) / 0.50)) */
    movsd   c0_75(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   c0_50(%rip), %xmm11
    maxsd   c0(%rip), %xmm11
    minsd   c1(%rip), %xmm11
    maxsd   %xmm10, %xmm11

    /* condition: u3 < u1? */
    ucomisd %xmm6, %xmm7
    jbe     .Lft1_false
    movsd   %xmm11, %xmm0
    jmp     .Lft1_done
.Lft1_false:
    movsd   c1(%rip), %xmm0
.Lft1_done:
    movsd   %xmm0, -1600(%rbp)       /* f_tilde[0] */

    /* ---- j = f-1 (cell index 3) ---- */
    movsd   88(%rax), %xmm0          /* p1 */
    movsd   144(%rax), %xmm1         /* p2 */
    movsd   200(%rax), %xmm2         /* p3 */
    movsd   256(%rax), %xmm3         /* p4 */
    movsd   312(%rax), %xmm4         /* p5 */
    movsd   208(%rax), %xmm5         /* gamma3 */
    movsd   152(%rax), %xmm6         /* u2 */
    movsd   264(%rax), %xmm7         /* u4 */

    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   abs_mask(%rip), %xmm8

    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    andpd   abs_mask(%rip), %xmm9
    movsd   eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9

    divsd   %xmm9, %xmm8

    mulsd   %xmm5, %xmm2
    movsd   %xmm8, %xmm9
    divsd   %xmm2, %xmm9

    movsd   c0_85(%rip), %xmm10
    subsd   %xmm8, %xmm10
    divsd   c0_10(%rip), %xmm10
    maxsd   c0(%rip), %xmm10
    minsd   c1(%rip), %xmm10

    movsd   c0_75(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   c0_50(%rip), %xmm11
    maxsd   c0(%rip), %xmm11
    minsd   c1(%rip), %xmm11
    maxsd   %xmm10, %xmm11

    ucomisd %xmm6, %xmm7
    jbe     .Lft2_false
    movsd   %xmm11, %xmm0
    jmp     .Lft2_done
.Lft2_false:
    movsd   c1(%rip), %xmm0
.Lft2_done:
    movsd   %xmm0, -1592(%rbp)       /* f_tilde[1] */

    /* ---- j = f (cell index 4) ---- */
    movsd   144(%rax), %xmm0         /* p2 */
    movsd   200(%rax), %xmm1         /* p3 */
    movsd   256(%rax), %xmm2         /* p4 */
    movsd   312(%rax), %xmm3         /* p5 */
    movsd   368(%rax), %xmm4         /* p6 */
    movsd   264(%rax), %xmm5         /* gamma4 */
    movsd   208(%rax), %xmm6         /* u3 */
    movsd   320(%rax), %xmm7         /* u5 */

    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   abs_mask(%rip), %xmm8

    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    andpd   abs_mask(%rip), %xmm9
    movsd   eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9

    divsd   %xmm9, %xmm8

    mulsd   %xmm5, %xmm2
    movsd   %xmm8, %xmm9
    divsd   %xmm2, %xmm9

    movsd   c0_85(%rip), %xmm10
    subsd   %xmm8, %xmm10
    divsd   c0_10(%rip), %xmm10
    maxsd   c0(%rip), %xmm10
    minsd   c1(%rip), %xmm10

    movsd   c0_75(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   c0_50(%rip), %xmm11
    maxsd   c0(%rip), %xmm11
    minsd   c1(%rip), %xmm11
    maxsd   %xmm10, %xmm11

    ucomisd %xmm6, %xmm7
    jbe     .Lft3_false
    movsd   %xmm11, %xmm0
    jmp     .Lft3_done
.Lft3_false:
    movsd   c1(%rip), %xmm0
.Lft3_done:
    movsd   %xmm0, -1584(%rbp)       /* f_tilde[2] */

    /* ---- j = f+1 (cell index 5) ---- */
    movsd   200(%rax), %xmm0         /* p3 */
    movsd   256(%rax), %xmm1         /* p4 */
    movsd   312(%rax), %xmm2         /* p5 */
    movsd   368(%rax), %xmm3         /* p6 */
    movsd   424(%rax), %xmm4         /* p7 */
    movsd   320(%rax), %xmm5         /* gamma5 */
    movsd   264(%rax), %xmm6         /* u4 */
    movsd   376(%rax), %xmm7         /* u6 */

    movsd   %xmm3, %xmm8
    subsd   %xmm1, %xmm8
    andpd   abs_mask(%rip), %xmm8

    movsd   %xmm4, %xmm9
    subsd   %xmm0, %xmm9
    andpd   abs_mask(%rip), %xmm9
    movsd   eta(%rip), %xmm10
    maxsd   %xmm10, %xmm9

    divsd   %xmm9, %xmm8

    mulsd   %xmm5, %xmm2
    movsd   %xmm8, %xmm9
    divsd   %xmm2, %xmm9

    movsd   c0_85(%rip), %xmm10
    subsd   %xmm8, %xmm10
    divsd   c0_10(%rip), %xmm10
    maxsd   c0(%rip), %xmm10
    minsd   c1(%rip), %xmm10

    movsd   c0_75(%rip), %xmm11
    subsd   %xmm9, %xmm11
    divsd   c0_50(%rip), %xmm11
    maxsd   c0(%rip), %xmm11
    minsd   c1(%rip), %xmm11
    maxsd   %xmm10, %xmm11

    ucomisd %xmm6, %xmm7
    jbe     .Lft4_false
    movsd   %xmm11, %xmm0
    jmp     .Lft4_done
.Lft4_false:
    movsd   c1(%rip), %xmm0
.Lft4_done:
    movsd   %xmm0, -1576(%rbp)       /* f_tilde[3] */

    /* Compute f_A = min(f_tilde[0], f_tilde[1], f_tilde[2]) */
    movsd   -1600(%rbp), %xmm0
    minsd   -1592(%rbp), %xmm0
    minsd   -1584(%rbp), %xmm0
    movsd   %xmm0, -1568(%rbp)       /* f_A */

    /* Compute f_B = min(f_tilde[1], f_tilde[2], f_tilde[3]) */
    movsd   -1592(%rbp), %xmm0
    minsd   -1584(%rbp), %xmm0
    minsd   -1576(%rbp), %xmm0
    movsd   %xmm0, -1560(%rbp)       /* f_B */

    /* ---------------------------------------------------------
     * Reconstruction for cell A (index3) and cell B (index4) for each of 7 variables
     * We'll store Q+_A in Q_PLUS (7 doubles at -1552(%rbp)) and Q-_B in Q_MINUS (7 doubles at -1504(%rbp))
     * --------------------------------------------------------- */
    leaq    -1552(%rbp), %r8         /* Q_PLUS */
    leaq    -1504(%rbp), %r9         /* Q_MINUS */

    xorl    %ecx, %ecx               /* v = 0 */
.Lrecon_loop:
    cmpq    $7, %rcx
    jge     .Lrecon_done

    /* Load 5 values for cell A: indices 1,2,3,4,5 (cells 1..5) */
    /* Load 5 values for cell B: indices 2,3,4,5,6 (cells 2..6) */
    /* variable offset = 8*v */
    movq    %rcx, %rax
    salq    $3, %rax                 /* 8*v */
    leaq    -512(%rbp), %rdx         /* CELL_DATA base */

    /* Cell A values */
    movsd   56(%rdx,%rax), %xmm0     /* q_{-2} (cell1) */
    movsd   112(%rdx,%rax), %xmm1    /* q_{-1} (cell2) */
    movsd   168(%rdx,%rax), %xmm2    /* q_0 (cell3) */
    movsd   224(%rdx,%rax), %xmm3    /* q_1 (cell4) */
    movsd   280(%rdx,%rax), %xmm4    /* q_2 (cell5) */

    /* Cell B values */
    movsd   112(%rdx,%rax), %xmm5    /* q_{-2} (cell2) */
    movsd   168(%rdx,%rax), %xmm6    /* q_{-1} (cell3) */
    movsd   224(%rdx,%rax), %xmm7    /* q_0 (cell4) */
    movsd   280(%rdx,%rax), %xmm8    /* q_1 (cell5) */
    movsd   336(%rdx,%rax), %xmm9    /* q_2 (cell6) */

    /* Save original q_0 for cell A and B */
    movsd   %xmm2, -1496(%rbp)       /* q0_A */
    movsd   %xmm7, -1488(%rbp)       /* q0_B */

    /* Load f_A and f_B */
    movsd   -1568(%rbp), %xmm10      /* f_A */
    movsd   -1560(%rbp), %xmm11      /* f_B */

    /* ---- Reconstruction for cell A (using xmm0-xmm4) ---- */
    /* Save the 5 q values for cell A and B on stack. */
    movsd   %xmm0, -1480(%rbp)       /* qA_m2 */
    movsd   %xmm1, -1472(%rbp)       /* qA_m1 */
    movsd   %xmm2, -1464(%rbp)       /* qA_0 */
    movsd   %xmm3, -1456(%rbp)       /* qA_p1 */
    movsd   %xmm4, -1448(%rbp)       /* qA_p2 */
    movsd   %xmm5, -1440(%rbp)       /* qB_m2 */
    movsd   %xmm6, -1432(%rbp)       /* qB_m1 */
    movsd   %xmm7, -1424(%rbp)       /* qB_0 */
    movsd   %xmm8, -1416(%rbp)       /* qB_p1 */
    movsd   %xmm9, -1408(%rbp)       /* qB_p2 */

    /* Compute P1, P2, P3 for cell A */
    /* P1 = 1/3*q_{-2} - 7/6*q_{-1} + 11/6*q_0 */
    movsd   -1480(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1472(%rbp), %xmm1
    mulsd   coeff_7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1464(%rbp), %xmm1
    mulsd   coeff_11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1400(%rbp)       /* P1_A */

    /* P2 = -1/6*q_{-1} + 5/6*q_0 + 1/3*q_1 */
    movsd   -1472(%rbp), %xmm0
    mulsd   coeff_1_6(%rip), %xmm0
    movsd   -1464(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   -1456(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, -1392(%rbp)       /* P2_A */

    /* P3 = 1/3*q_0 + 5/6*q_1 - 1/6*q_2 */
    movsd   -1464(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1456(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1448(%rbp), %xmm1
    mulsd   coeff_1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -1384(%rbp)       /* P3_A */

    /* M1 = -1/6*q_{-2} + 5/6*q_{-1} + 1/3*q_0 */
    movsd   -1480(%rbp), %xmm0
    mulsd   coeff_1_6(%rip), %xmm0
    movsd   -1472(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   -1464(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, -1376(%rbp)       /* M1_A */

    /* M2 = 1/3*q_{-1} + 5/6*q_0 - 1/6*q_1 */
    movsd   -1472(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1464(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1456(%rbp), %xmm1
    mulsd   coeff_1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -1368(%rbp)       /* M2_A */

    /* M3 = 11/6*q_0 - 7/6*q_1 + 1/3*q_2 */
    movsd   -1464(%rbp), %xmm0
    mulsd   coeff_11_6(%rip), %xmm0
    movsd   -1456(%rbp), %xmm1
    mulsd   coeff_7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1448(%rbp), %xmm1
    mulsd   coeff_1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1360(%rbp)       /* M3_A */

    /* beta1 = 13/12*(q_{-2} - 2q_{-1} + q_0)^2 + 1/4*(q_{-2} - 4q_{-1} + 3q_0)^2 */
    movsd   -1480(%rbp), %xmm0
    movsd   -1472(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1464(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1480(%rbp), %xmm1
    movsd   -1472(%rbp), %xmm2
    mulsd   c4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -1464(%rbp), %xmm2
    mulsd   c3(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1352(%rbp)       /* beta1_A */

    /* beta2 = 13/12*(q_{-1} - 2q_0 + q_1)^2 + 1/4*(q_{-1} - q_1)^2 */
    movsd   -1472(%rbp), %xmm0
    movsd   -1464(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1456(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1472(%rbp), %xmm1
    subsd   -1456(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1344(%rbp)       /* beta2_A */

    /* beta3 = 13/12*(q_0 - 2q_1 + q_2)^2 + 1/4*(3q_0 - 4q_1 + q_2)^2 */
    movsd   -1464(%rbp), %xmm0
    movsd   -1456(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1448(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1464(%rbp), %xmm1
    mulsd   c3(%rip), %xmm1
    movsd   -1456(%rbp), %xmm2
    mulsd   c4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   -1448(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1336(%rbp)       /* beta3_A */

    /* tau5 = |beta1 - beta3| */
    movsd   -1352(%rbp), %xmm0
    subsd   -1336(%rbp), %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, -1328(%rbp)       /* tau5_A */

    /* alpha^+_k = g^+_k * (1 + tau5 / (beta_k + 1e-36)) */
    /* gplus = (0.1, 0.6, 0.3) */
    /* k=1 */
    movsd   -1352(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus(%rip), %xmm1       /* 0.1 */
    movsd   %xmm1, -1320(%rbp)       /* alpha1+ */
    /* k=2 */
    movsd   -1344(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus+8(%rip), %xmm1     /* 0.6 */
    movsd   %xmm1, -1312(%rbp)       /* alpha2+ */
    /* k=3 */
    movsd   -1336(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus+16(%rip), %xmm1    /* 0.3 */
    movsd   %xmm1, -1304(%rbp)       /* alpha3+ */

    /* sum alpha+ */
    movsd   -1320(%rbp), %xmm0
    addsd   -1312(%rbp), %xmm0
    addsd   -1304(%rbp), %xmm0
    movsd   %xmm0, -1296(%rbp)       /* sum_alpha+ */

    /* omega^+_k = alpha^+_k / sum */
    movsd   -1320(%rbp), %xmm0
    divsd   -1296(%rbp), %xmm0
    movsd   %xmm0, -1288(%rbp)       /* omega1+ */
    movsd   -1312(%rbp), %xmm0
    divsd   -1296(%rbp), %xmm0
    movsd   %xmm0, -1280(%rbp)       /* omega2+ */
    movsd   -1304(%rbp), %xmm0
    divsd   -1296(%rbp), %xmm0
    movsd   %xmm0, -1272(%rbp)       /* omega3+ */

    /* q+_A = f_A * sum_k omega^+_k P_k + (1 - f_A) * q_0 */
    movsd   -1288(%rbp), %xmm0
    mulsd   -1400(%rbp), %xmm0       /* omega1+ * P1 */
    movsd   -1280(%rbp), %xmm1
    mulsd   -1392(%rbp), %xmm1       /* omega2+ * P2 */
    addsd   %xmm1, %xmm0
    movsd   -1272(%rbp), %xmm1
    mulsd   -1384(%rbp), %xmm1       /* omega3+ * P3 */
    addsd   %xmm1, %xmm0
    mulsd   -1568(%rbp), %xmm0       /* f_A * sum */
    movsd   -1464(%rbp), %xmm1       /* q0_A */
    movsd   c1(%rip), %xmm2
    subsd   -1568(%rbp), %xmm2       /* 1 - f_A */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1264(%rbp)       /* q+_A preliminary */

    /* Now alpha^-_k = g^-_k * (1 + tau5 / (beta_k + 1e-36)) */
    /* gminus = (0.3, 0.6, 0.1) */
    movsd   -1352(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus(%rip), %xmm1      /* 0.3 */
    movsd   %xmm1, -1256(%rbp)       /* alpha1- */
    movsd   -1344(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus+8(%rip), %xmm1    /* 0.6 */
    movsd   %xmm1, -1248(%rbp)       /* alpha2- */
    movsd   -1336(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1328(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus+16(%rip), %xmm1   /* 0.1 */
    movsd   %xmm1, -1240(%rbp)       /* alpha3- */

    /* sum alpha- */
    movsd   -1256(%rbp), %xmm0
    addsd   -1248(%rbp), %xmm0
    addsd   -1240(%rbp), %xmm0
    movsd   %xmm0, -1232(%rbp)       /* sum_alpha- */

    /* omega^-_k */
    movsd   -1256(%rbp), %xmm0
    divsd   -1232(%rbp), %xmm0
    movsd   %xmm0, -1224(%rbp)       /* omega1- */
    movsd   -1248(%rbp), %xmm0
    divsd   -1232(%rbp), %xmm0
    movsd   %xmm0, -1216(%rbp)       /* omega2- */
    movsd   -1240(%rbp), %xmm0
    divsd   -1232(%rbp), %xmm0
    movsd   %xmm0, -1208(%rbp)       /* omega3- */

    /* q-_A = f_A * sum_k omega^-_k M_k + (1 - f_A) * q_0 */
    movsd   -1224(%rbp), %xmm0
    mulsd   -1376(%rbp), %xmm0       /* omega1- * M1 */
    movsd   -1216(%rbp), %xmm1
    mulsd   -1368(%rbp), %xmm1       /* omega2- * M2 */
    addsd   %xmm1, %xmm0
    movsd   -1208(%rbp), %xmm1
    mulsd   -1360(%rbp), %xmm1       /* omega3- * M3 */
    addsd   %xmm1, %xmm0
    mulsd   -1568(%rbp), %xmm0       /* f_A * sum */
    movsd   -1464(%rbp), %xmm1       /* q0_A */
    movsd   c1(%rip), %xmm2
    subsd   -1568(%rbp), %xmm2       /* 1 - f_A */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1200(%rbp)       /* q-_A preliminary */

    /* Check if (q+_A - q0_A)*(q0_A - q-_A) <= 0 */
    movsd   -1264(%rbp), %xmm0
    subsd   -1464(%rbp), %xmm0       /* q+_A - q0_A */
    movsd   -1464(%rbp), %xmm1
    subsd   -1200(%rbp), %xmm1       /* q0_A - q-_A */
    mulsd   %xmm1, %xmm0
    ucomisd c0(%rip), %xmm0
    jbe     .Lreset_A
    jmp     .Lstore_A
.Lreset_A:
    movsd   -1464(%rbp), %xmm0
    movsd   %xmm0, -1264(%rbp)       /* q+_A = q0_A */
    movsd   %xmm0, -1200(%rbp)       /* q-_A = q0_A */
.Lstore_A:
    movsd   -1264(%rbp), %xmm0
    movsd   %xmm0, (%r8,%rcx,8)      /* store Q_PLUS[v] */

    /* ---- Reconstruction for cell B (using saved qB values) ---- */
    /* P1_B = 1/3*qB_m2 - 7/6*qB_m1 + 11/6*qB_0 */
    movsd   -1440(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1432(%rbp), %xmm1
    mulsd   coeff_7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1424(%rbp), %xmm1
    mulsd   coeff_11_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1192(%rbp)       /* P1_B */

    /* P2_B = -1/6*qB_m1 + 5/6*qB_0 + 1/3*qB_p1 */
    movsd   -1432(%rbp), %xmm0
    mulsd   coeff_1_6(%rip), %xmm0
    movsd   -1424(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   -1416(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, -1184(%rbp)       /* P2_B */

    /* P3_B = 1/3*qB_0 + 5/6*qB_p1 - 1/6*qB_p2 */
    movsd   -1424(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1416(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1408(%rbp), %xmm1
    mulsd   coeff_1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -1176(%rbp)       /* P3_B */

    /* M1_B = -1/6*qB_m2 + 5/6*qB_m1 + 1/3*qB_0 */
    movsd   -1440(%rbp), %xmm0
    mulsd   coeff_1_6(%rip), %xmm0
    movsd   -1432(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   -1424(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, -1168(%rbp)       /* M1_B */

    /* M2_B = 1/3*qB_m1 + 5/6*qB_0 - 1/6*qB_p1 */
    movsd   -1432(%rbp), %xmm0
    mulsd   coeff_1_3(%rip), %xmm0
    movsd   -1424(%rbp), %xmm1
    mulsd   coeff_5_6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1416(%rbp), %xmm1
    mulsd   coeff_1_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -1160(%rbp)       /* M2_B */

    /* M3_B = 11/6*qB_0 - 7/6*qB_p1 + 1/3*qB_p2 */
    movsd   -1424(%rbp), %xmm0
    mulsd   coeff_11_6(%rip), %xmm0
    movsd   -1416(%rbp), %xmm1
    mulsd   coeff_7_6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   -1408(%rbp), %xmm1
    mulsd   coeff_1_3(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1152(%rbp)       /* M3_B */

    /* beta1_B */
    movsd   -1440(%rbp), %xmm0
    movsd   -1432(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1424(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1440(%rbp), %xmm1
    movsd   -1432(%rbp), %xmm2
    mulsd   c4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -1424(%rbp), %xmm2
    mulsd   c3(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1144(%rbp)       /* beta1_B */

    /* beta2_B */
    movsd   -1432(%rbp), %xmm0
    movsd   -1424(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1416(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1432(%rbp), %xmm1
    subsd   -1416(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1136(%rbp)       /* beta2_B */

    /* beta3_B */
    movsd   -1424(%rbp), %xmm0
    movsd   -1416(%rbp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    addsd   -1408(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   coeff_13_12(%rip), %xmm0
    movsd   -1424(%rbp), %xmm1
    mulsd   c3(%rip), %xmm1
    movsd   -1416(%rbp), %xmm2
    mulsd   c4(%rip), %xmm2
    subsd   %xmm2, %xmm1
    addsd   -1408(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   coeff_1_4(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1128(%rbp)       /* beta3_B */

    /* tau5_B = |beta1_B - beta3_B| */
    movsd   -1144(%rbp), %xmm0
    subsd   -1128(%rbp), %xmm0
    andpd   abs_mask(%rip), %xmm0
    movsd   %xmm0, -1120(%rbp)       /* tau5_B */

    /* alpha^+ for B */
    movsd   -1144(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus(%rip), %xmm1
    movsd   %xmm1, -1112(%rbp)
    movsd   -1136(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus+8(%rip), %xmm1
    movsd   %xmm1, -1104(%rbp)
    movsd   -1128(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gplus+16(%rip), %xmm1
    movsd   %xmm1, -1096(%rbp)

    /* sum alpha+ B */
    movsd   -1112(%rbp), %xmm0
    addsd   -1104(%rbp), %xmm0
    addsd   -1096(%rbp), %xmm0
    movsd   %xmm0, -1088(%rbp)

    /* omega+ B */
    movsd   -1112(%rbp), %xmm0
    divsd   -1088(%rbp), %xmm0
    movsd   %xmm0, -1080(%rbp)
    movsd   -1104(%rbp), %xmm0
    divsd   -1088(%rbp), %xmm0
    movsd   %xmm0, -1072(%rbp)
    movsd   -1096(%rbp), %xmm0
    divsd   -1088(%rbp), %xmm0
    movsd   %xmm0, -1064(%rbp)

    /* q+_B = f_B * sum omega+_k P_k + (1 - f_B) * qB_0 */
    movsd   -1080(%rbp), %xmm0
    mulsd   -1192(%rbp), %xmm0
    movsd   -1072(%rbp), %xmm1
    mulsd   -1184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1064(%rbp), %xmm1
    mulsd   -1176(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -1560(%rbp), %xmm0
    movsd   -1424(%rbp), %xmm1
    movsd   c1(%rip), %xmm2
    subsd   -1560(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -1056(%rbp)

    /* alpha- B */
    movsd   -1144(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus(%rip), %xmm1
    movsd   %xmm1, -1048(%rbp)
    movsd   -1136(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus+8(%rip), %xmm1
    movsd   %xmm1, -1040(%rbp)
    movsd   -1128(%rbp), %xmm0
    addsd   eps_weno(%rip), %xmm0
    movsd   -1120(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   c1(%rip), %xmm1
    mulsd   gminus+16(%rip), %xmm1
    movsd   %xmm1, -1032(%rbp)

    /* sum alpha- B */
    movsd   -1048(%rbp), %xmm0
    addsd   -1040(%rbp), %xmm0
    addsd   -1032(%rbp), %xmm0
    movsd   %xmm0, -1024(%rbp)

    /* omega- B */
    movsd   -1048(%rbp), %xmm0
    divsd   -1024(%rbp), %xmm0
    movsd   %xmm0, -1016(%rbp)
    movsd   -1040(%rbp), %xmm0
    divsd   -1024(%rbp), %xmm0
    movsd   %xmm0, -1008(%rbp)
    movsd   -1032(%rbp), %xmm0
    divsd   -1024(%rbp), %xmm0
    movsd   %xmm0, -1000(%rbp)

    /* q-_B = f_B * sum omega-_k M_k + (1 - f_B) * qB_0 */
    movsd   -1016(%rbp), %xmm0
    mulsd   -1168(%rbp), %xmm0
    movsd   -1008(%rbp), %xmm1
    mulsd   -1160(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   -1000(%rbp), %xmm1
    mulsd   -1152(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -1560(%rbp), %xmm0
    movsd   -1424(%rbp), %xmm1
    movsd   c1(%rip), %xmm2
    subsd   -1560(%rbp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -992(%rbp)

    /* Check condition for B */
    movsd   -1056(%rbp), %xmm0
    subsd   -1424(%rbp), %xmm0
    movsd   -1424(%rbp), %xmm1
    subsd   -992(%rbp), %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd c0(%rip), %xmm0
    jbe     .Lreset_B
    jmp     .Lstore_B
.Lreset_B:
    movsd   -1424(%rbp), %xmm0
    movsd   %xmm0, -1056(%rbp)
    movsd   %xmm0, -992(%rbp)
.Lstore_B:
    movsd   -992(%rbp), %xmm0
    movsd   %xmm0, (%r9,%rcx,8)      /* store Q_MINUS[v] */

    incq    %rcx
    jmp     .Lrecon_loop
.Lrecon_done:

    /* ---------------------------------------------------------
     * Face states: V_L = Q+_A, V_R = Q-_B
     * Apply floors: rho_s <- max(rho_min, rho_s), p_s <- max(p_min, p_s)
     * rho_min = smalldens, p_min = smallpres
     * Q_PLUS: 0=rho, 1=u, 2=v, 3=w, 4=p, 5=gamma, 6=eps
     * Q_MINUS: same
     * --------------------------------------------------------- */
    movsd   -88(%rbp), %xmm0         /* smalldens */
    movsd   -96(%rbp), %xmm1         /* smallpres */
    /* Left state */
    movsd   -1552(%rbp), %xmm2       /* rho_L */
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, -1552(%rbp)
    movsd   -1520(%rbp), %xmm2       /* p_L */
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, -1520(%rbp)
    /* Right state */
    movsd   -1504(%rbp), %xmm2       /* rho_R */
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, -1504(%rbp)
    movsd   -1472(%rbp), %xmm2       /* p_R */
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, -1472(%rbp)

    /* H = (shock_A != 0) or (shock_B != 0) */
    movq    %rdi, %rax               /* f */
    movb    (%r14,%rax,8), %al       /* shock[f] (shock_A) */
    testb   %al, %al
    setne   %al
    movq    %rdi, %rax
    incq    %rax
    movb    (%r14,%rax,8), %bl       /* shock[f+1] (shock_B) */
    testb   %bl, %bl
    setne   %bl
    orb     %bl, %al
    movzbq  %al, %rax                /* H in rax (0 or 1) */

    /* ---------------------------------------------------------
     * Compute common quantities for Riemann solvers
     * --------------------------------------------------------- */
    /* Load left state */
    movsd   -1552(%rbp), %xmm0       /* rho_L */
    movsd   -1544(%rbp), %xmm1       /* u_L */
    movsd   -1536(%rbp), %xmm2       /* v_L */
    movsd   -1528(%rbp), %xmm3       /* w_L */
    movsd   -1520(%rbp), %xmm4       /* p_L */
    movsd   -1512(%rbp), %xmm5       /* gamma_L */
    movsd   -1504(%rbp), %xmm6       /* rho_R */
    movsd   -1496(%rbp), %xmm7       /* u_R */
    movsd   -1488(%rbp), %xmm8       /* v_R */
    movsd   -1480(%rbp), %xmm9       /* w_R */
    movsd   -1472(%rbp), %xmm10      /* p_R */
    movsd   -1464(%rbp), %xmm11      /* gamma_R */

    /* Compute sound speeds */
    movsd   %xmm5, %xmm12
    mulsd   %xmm4, %xmm12
    divsd   %xmm0, %xmm12
    sqrtsd  %xmm12, %xmm12           /* c_L */
    movsd   %xmm11, %xmm13
    mulsd   %xmm10, %xmm13
    divsd   %xmm6, %xmm13
    sqrtsd  %xmm13, %xmm13           /* c_R */

    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd   %xmm1, %xmm14
    subsd   %xmm12, %xmm14
    movsd   %xmm7, %xmm15
    subsd   %xmm13, %xmm15
    minsd   %xmm15, %xmm14           /* S_L in xmm14 */

    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd   %xmm1, %xmm15
    addsd   %xmm12, %xmm15
    movsd   %xmm7, %xmm12
    addsd   %xmm13, %xmm12
    maxsd   %xmm12, %xmm15           /* S_R in xmm15 */

    /* Compute E_L, E_R */
    movsd   -1504(%rbp), %xmm12      /* eps_L (Q_PLUS[6]) */
    movsd   %xmm1, %xmm13
    mulsd   %xmm1, %xmm13            /* u^2 */
    movsd   %xmm2, %xmm0
    mulsd   %xmm2, %xmm0             /* v^2 */
    addsd   %xmm0, %xmm13
    movsd   %xmm3, %xmm0
    mulsd   %xmm3, %xmm0             /* w^2 */
    addsd   %xmm0, %xmm13
    mulsd   -1552(%rbp), %xmm13      /* rho * (u^2+v^2+w^2) */
    movsd   chalf(%rip), %xmm0
    mulsd   %xmm0, %xmm13            /* 0.5 * rho * (u^2+v^2+w^2) */
    addsd   -1504(%rbp), %xmm13      /* + eps_L -> E_L in xmm13 */

    movsd   -1456(%rbp), %xmm12      /* eps_R (Q_MINUS[6]) */
    movsd   %xmm7, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm9, %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   -1504(%rbp), %xmm0       /* rho_R * (u^2+v^2+w^2) */
    movsd   chalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   -1456(%rbp), %xmm0       /* + eps_R -> E_R in xmm0 */

    /* Compute F_L and F_R */
    /* F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    /* F_L components: fl0..fl4 */
    movsd   -1552(%rbp), %xmm1       /* rho_L */
    mulsd   -1544(%rbp), %xmm1
    movsd   %xmm1, -900(%rbp)
    movsd   -1544(%rbp), %xmm1
    mulsd   -1544(%rbp), %xmm1
    mulsd   -1552(%rbp), %xmm1
    addsd   -1520(%rbp), %xmm1
    movsd   %xmm1, -892(%rbp)
    movsd   -1552(%rbp), %xmm1
    mulsd   -1544(%rbp), %xmm1
    mulsd   -1536(%rbp), %xmm1
    movsd   %xmm1, -884(%rbp)
    movsd   -1552(%rbp), %xmm1
    mulsd   -1544(%rbp), %xmm1
    mulsd   -1528(%rbp), %xmm1
    movsd   %xmm1, -876(%rbp)
    movsd   %xmm13, %xmm1            /* E_L */
    addsd   -1520(%rbp), %xmm1
    mulsd   -1544(%rbp), %xmm1
    movsd   %xmm1, -868(%rbp)

    /* F_R */
    movsd   -1504(%rbp), %xmm1       /* rho_R */
    mulsd   -1496(%rbp), %xmm1
    movsd   %xmm1, -860(%rbp)
    movsd   -1496(%rbp), %xmm1
    mulsd   -1496(%rbp), %xmm1
    mulsd   -1504(%rbp), %xmm1
    addsd   -1472(%rbp), %xmm1
    movsd   %xmm1, -852(%rbp)
    movsd   -1504(%rbp), %xmm1
    mulsd   -1496(%rbp), %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   %xmm1, -844(%rbp)
    movsd   -1504(%rbp), %xmm1
    mulsd   -1496(%rbp), %xmm1
    mulsd   -1480(%rbp), %xmm1
    movsd   %xmm1, -836(%rbp)
    movsd   %xmm0, %xmm1             /* E_R */
    addsd   -1472(%rbp), %xmm1
    mulsd   -1496(%rbp), %xmm1
    movsd   %xmm1, -828(%rbp)

    /* U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L) */
    movsd   -1552(%rbp), %xmm1
    movsd   %xmm1, -820(%rbp)        /* U_L[0] */
    movsd   -1552(%rbp), %xmm1
    mulsd   -1544(%rbp), %xmm1
    movsd   %xmm1, -812(%rbp)        /* U_L[1] */
    movsd   -1552(%rbp), %xmm1
    mulsd   -1536(%rbp), %xmm1
    movsd   %xmm1, -804(%rbp)        /* U_L[2] */
    movsd   -1552(%rbp), %xmm1
    mulsd   -1528(%rbp), %xmm1
    movsd   %xmm1, -796(%rbp)        /* U_L[3] */
    movsd   %xmm13, %xmm1
    movsd   %xmm1, -788(%rbp)        /* U_L[4] */

    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    movsd   -1504(%rbp), %xmm1
    movsd   %xmm1, -780(%rbp)        /* U_R[0] */
    movsd   -1504(%rbp), %xmm1
    mulsd   -1496(%rbp), %xmm1
    movsd   %xmm1, -772(%rbp)        /* U_R[1] */
    movsd   -1504(%rbp), %xmm1
    mulsd   -1488(%rbp), %xmm1
    movsd   %xmm1, -764(%rbp)        /* U_R[2] */
    movsd   -1504(%rbp), %xmm1
    mulsd   -1480(%rbp), %xmm1
    movsd   %xmm1, -756(%rbp)        /* U_R[3] */
    movsd   %xmm0, %xmm1
    movsd   %xmm1, -748(%rbp)        /* U_R[4] */

    /* Save S_L and S_R */
    movsd   %xmm14, -740(%rbp)       /* S_L */
    movsd   %xmm15, -732(%rbp)       /* S_R */

    /* ---------------------------------------------------------
     * Choose Riemann solver
     * --------------------------------------------------------- */
    testq   %rbx, %rbx               /* hybrid */
    jz      .Lstandard_riemann
    testq   %rax, %rax               /* H */
    jz      .Lstandard_riemann

    /* Hybrid Riemann solver */
    /* S_L in -740, S_R in -732, F_L in -900..-868, F_R in -860..-828, U_L in -820..-788, U_R in -780..-748 */
    movsd   c0(%rip), %xmm0
    ucomisd %xmm0, -740(%rbp)        /* S_L > 0? */
    ja      .Lhybrid_FL
    ucomisd %xmm0, -732(%rbp)        /* S_R < 0? */
    jb      .Lhybrid_FR

    /* Else: compute hybrid flux */
    /* denominator = S_R - S_L */
    movsd   -732(%rbp), %xmm0
    subsd   -740(%rbp), %xmm0        /* S_R - S_L */

    /* Component 0: mass */
    movsd   -900(%rbp), %xmm1        /* F_L[0] */
    mulsd   -732(%rbp), %xmm1        /* S_R * F_L[0] */
    movsd   -860(%rbp), %xmm2        /* F_R[0] */
    mulsd   -740(%rbp), %xmm2        /* S_L * F_R[0] */
    subsd   %xmm2, %xmm1             /* S_R*F_L - S_L*F_R */
    movsd   -780(%rbp), %xmm2        /* U_R[0] */
    subsd   -820(%rbp), %xmm2        /* U_R[0] - U_L[0] */
    mulsd   -732(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2        /* S_R*S_L*(U_R - U_L) */
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -800(%rbp)

    /* Component 1: x-momentum */
    movsd   -892(%rbp), %xmm1
    mulsd   -732(%rbp), %xmm1
    movsd   -852(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -772(%rbp), %xmm2
    subsd   -812(%rbp), %xmm2
    mulsd   -732(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -792(%rbp)

    /* Component 2: y-momentum */
    movsd   -884(%rbp), %xmm1
    mulsd   -732(%rbp), %xmm1
    movsd   -844(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -764(%rbp), %xmm2
    subsd   -804(%rbp), %xmm2
    mulsd   -732(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -784(%rbp)

    /* Component 3: z-momentum */
    movsd   -876(%rbp), %xmm1
    mulsd   -732(%rbp), %xmm1
    movsd   -836(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -756(%rbp), %xmm2
    subsd   -796(%rbp), %xmm2
    mulsd   -732(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -776(%rbp)

    /* Component 4: energy */
    movsd   -868(%rbp), %xmm1
    mulsd   -732(%rbp), %xmm1
    movsd   -828(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   -748(%rbp), %xmm2
    subsd   -788(%rbp), %xmm2
    mulsd   -732(%rbp), %xmm2
    mulsd   -740(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -768(%rbp)

    jmp     .Ladd_viscosity

.Lhybrid_FL:
    /* flux = F_L */
    movsd   -900(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)
    movsd   -892(%rbp), %xmm0
    movsd   %xmm0, -792(%rbp)
    movsd   -884(%rbp), %xmm0
    movsd   %xmm0, -784(%rbp)
    movsd   -876(%rbp), %xmm0
    movsd   %xmm0, -776(%rbp)
    movsd   -868(%rbp), %xmm0
    movsd   %xmm0, -768(%rbp)
    jmp     .Ladd_viscosity

.Lhybrid_FR:
    /* flux = F_R */
    movsd   -860(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)
    movsd   -852(%rbp), %xmm0
    movsd   %xmm0, -792(%rbp)
    movsd   -844(%rbp), %xmm0
    movsd   %xmm0, -784(%rbp)
    movsd   -836(%rbp), %xmm0
    movsd   %xmm0, -776(%rbp)
    movsd   -828(%rbp), %xmm0
    movsd   %xmm0, -768(%rbp)
    jmp     .Ladd_viscosity

.Lstandard_riemann:
    /* Standard Riemann solver with tiny check */
    movsd   -80(%rbp), %xmm0         /* tiny */
    /* if (0 < rho_s < tau) or (0 < p_s < tau) for either side -> F^R = 0 */
    movsd   -1552(%rbp), %xmm1       /* rho_L */
    ucomisd %xmm0, %xmm1
    jbe     .Lriemann_zero
    movsd   -1504(%rbp), %xmm1       /* rho_R */
    ucomisd %xmm0, %xmm1
    jbe     .Lriemann_zero
    movsd   -1520(%rbp), %xmm1       /* p_L */
    ucomisd %xmm0, %xmm1
    jbe     .Lriemann_zero
    movsd   -1472(%rbp), %xmm1       /* p_R */
    ucomisd %xmm0, %xmm1
    jbe     .Lriemann_zero

    /* Compute q_star */
    /* q* = (rho_R*u_R*(S_R - u_R) - rho_L*u_L*(S_L - u_L) + p_L - p_R) / (rho_R*(S_R - u_R) - rho_L*(S_L - u_L)) */
    movsd   -732(%rbp), %xmm1        /* S_R */
    subsd   -1496(%rbp), %xmm1       /* S_R - u_R */
    movsd   -1504(%rbp), %xmm2
    mulsd   -1496(%rbp), %xmm2
    mulsd   %xmm1, %xmm2             /* rho_R*u_R*(S_R - u_R) */
    movsd   -740(%rbp), %xmm1        /* S_L */
    subsd   -1544(%rbp), %xmm1       /* S_L - u_L */
    movsd   -1552(%rbp), %xmm3
    mulsd   -1544(%rbp), %xmm3
    mulsd   %xmm1, %xmm3             /* rho_L*u_L*(S_L - u_L) */
    movsd   %xmm2, %xmm1
    subsd   %xmm3, %xmm1             /* numerator part1 */
    movsd   -1520(%rbp), %xmm3
    subsd   -1472(%rbp), %xmm3       /* p_L - p_R */
    addsd   %xmm3, %xmm1             /* numerator */
    /* denominator */
    movsd   -1504(%rbp), %xmm2
    movsd   -732(%rbp), %xmm2        /* S_R */
    subsd   -1496(%rbp), %xmm2       /* S_R - u_R */
    mulsd   -1504(%rbp), %xmm2       /* rho_R*(S_R - u_R) */
    movsd   -740(%rbp), %xmm3        /* S_L */
    subsd   -1544(%rbp), %xmm3       /* S_L - u_L */
    mulsd   -1552(%rbp), %xmm3       /* rho_L*(S_L - u_L) */
    subsd   %xmm3, %xmm2             /* denominator */
    divsd   %xmm2, %xmm1             /* q_star in xmm1 */

    /* p_star = rho_L*(S_L - u_L)*(q_star - u_L) + p_L */
    movsd   -740(%rbp), %xmm2        /* S_L */
    subsd   -1544(%rbp), %xmm2       /* S_L - u_L */
    mulsd   -1552(%rbp), %xmm2       /* rho_L*(S_L - u_L) */
    movsd   %xmm1, %xmm3             /* q_star */
    subsd   -1544(%rbp), %xmm3       /* q_star - u_L */
    mulsd   %xmm3, %xmm2
    addsd   -1520(%rbp), %xmm2       /* p_star in xmm2 */

    /* Compute N_L, D_L, N_R, D_R */
    movsd   -740(%rbp), %xmm3        /* S_L */
    subsd   -1544(%rbp), %xmm3       /* N_L = S_L - u_L */
    movsd   -740(%rbp), %xmm4        /* S_L */
    subsd   %xmm1, %xmm4             /* D_L = S_L - q_star */
    movsd   -732(%rbp), %xmm5        /* S_R */
    subsd   -1496(%rbp), %xmm5       /* N_R = S_R - u_R */
    movsd   -732(%rbp), %xmm6        /* S_R */
    subsd   %xmm1, %xmm6             /* D_R = S_R - q_star */

    /* Compute U*_L and U*_R */
    /* U*_L = (rho_L*N_L/D_L, rho_L*N_L/D_L * q_star, rho_L*v_L*N_L/D_L, rho_L*w_L*N_L/D_L, (E_L*N_L + p_star*q_star - p_L*u_L)/D_L) */
    movsd   %xmm3, %xmm7             /* N_L */
    divsd   %xmm4, %xmm7             /* N_L/D_L */
    movsd   -1552(%rbp), %xmm8
    mulsd   %xmm7, %xmm8             /* rho_L*N_L/D_L -> U*_L[0] */
    movsd   %xmm8, %xmm9
    mulsd   %xmm1, %xmm9             /* * q_star -> U*_L[1] */
    movsd   -1536(%rbp), %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   -1552(%rbp), %xmm10      /* rho_L*v_L*N_L/D_L -> U*_L[2] */
    movsd   -1528(%rbp), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   -1552(%rbp), %xmm11      /* rho_L*w_L*N_L/D_L -> U*_L[3] */
    /* U*_L[4] = (E_L*N_L + p_star*q_star - p_L*u_L)/D_L */
    movsd   -788(%rbp), %xmm12       /* E_L */
    mulsd   %xmm3, %xmm12            /* E_L*N_L */
    movsd   %xmm2, %xmm13            /* p_star */
    mulsd   %xmm1, %xmm13            /* p_star*q_star */
    addsd   %xmm13, %xmm12
    movsd   -1520(%rbp), %xmm13
    mulsd   -1544(%rbp), %xmm13      /* p_L*u_L */
    subsd   %xmm13, %xmm12
    divsd   %xmm4, %xmm12            /* U*_L[4] */

    /* U*_R similarly */
    movsd   %xmm5, %xmm7             /* N_R */
    divsd   %xmm6, %xmm7             /* N_R/D_R */
    movsd   -1504(%rbp), %xmm8
    mulsd   %xmm7, %xmm8             /* U*_R[0] */
    movsd   %xmm8, %xmm9
    mulsd   %xmm1, %xmm9             /* U*_R[1] */
    movsd   -1488(%rbp), %xmm10
    mulsd   %xmm7, %xmm10
    mulsd   -1504(%rbp), %xmm10      /* U*_R[2] */
    movsd   -1480(%rbp), %xmm11
    mulsd   %xmm7, %xmm11
    mulsd   -1504(%rbp), %xmm11      /* U*_R[3] */
    movsd   -748(%rbp), %xmm12       /* E_R */
    mulsd   %xmm5, %xmm12            /* E_R*N_R */
    movsd   %xmm2, %xmm13            /* p_star */
    mulsd   %xmm1, %xmm13            /* p_star*q_star */
    addsd   %xmm13, %xmm12
    movsd   -1472(%rbp), %xmm13
    mulsd   -1496(%rbp), %xmm13      /* p_R*u_R */
    subsd   %xmm13, %xmm12
    divsd   %xmm6, %xmm12            /* U*_R[4] */

    /* Now compute flux based on S_L, S_R, q_star */
    /* S_L in %xmm3? Actually S_L is in -740, S_R in -732, q_star in %xmm1 */
    movsd   -740(%rbp), %xmm3        /* S_L */
    movsd   -732(%rbp), %xmm4        /* S_R */
    movsd   c0(%rip), %xmm5
    ucomisd   %xmm5, %xmm3           /* compare 0 and S_L */
    jbe     .Lflux_FL                /* if S_L >= 0 */

    /* S_L < 0 */
    ucomisd   %xmm5, %xmm1           /* q_star >= 0? */
    jae     .Lflux_FL_SL             /* if q_star >= 0 */

    /* q_star < 0 */
    ucomisd   %xmm5, %xmm4           /* S_R >= 0? */
    jbe     .Lflux_FR_SR             /* if S_R >= 0 */

    /* S_R < 0 */
    /* flux = F_R */
    movsd   -860(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)
    movsd   -852(%rbp), %xmm0
    movsd   %xmm0, -792(%rbp)
    movsd   -844(%rbp), %xmm0
    movsd   %xmm0, -784(%rbp)
    movsd   -836(%rbp), %xmm0
    movsd   %xmm0, -776(%rbp)
    movsd   -828(%rbp), %xmm0
    movsd   %xmm0, -768(%rbp)
    jmp     .Ladd_viscosity

.Lflux_FR_SR:
    /* flux = F_R + S_R*(U*_R - U_R) */
    /* U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R) */
    /* Compute U*_R - U_R */
    movsd   -1504(%rbp), %xmm0       /* rho_R */
    subsd   %xmm0, %xmm8             /* U*_R[0] - rho_R */
    mulsd   %xmm4, %xmm8             /* S_R * diff */
    addsd   -860(%rbp), %xmm8        /* + F_R[0] */
    movsd   %xmm8, -800(%rbp)

    movsd   -1504(%rbp), %xmm0
    mulsd   -1496(%rbp), %xmm0       /* rho_R*u_R */
    subsd   %xmm0, %xmm9             /* U*_R[1] - rho_R*u_R */
    mulsd   %xmm4, %xmm9
    addsd   -852(%rbp), %xmm9
    movsd   %xmm9, -792(%rbp)

    movsd   -1504(%rbp), %xmm0
    mulsd   -1488(%rbp), %xmm0       /* rho_R*v_R */
    subsd   %xmm0, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   -844(%rbp), %xmm10
    movsd   %xmm10, -784(%rbp)

    movsd   -1504(%rbp), %xmm0
    mulsd   -1480(%rbp), %xmm0       /* rho_R*w_R */
    subsd   %xmm0, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   -836(%rbp), %xmm11
    movsd   %xmm11, -776(%rbp)

    /* E_R */
    movsd   -748(%rbp), %xmm0        /* E_R */
    subsd   %xmm0, %xmm12            /* U*_R[4] - E_R */
    mulsd   %xmm4, %xmm12
    addsd   -828(%rbp), %xmm12
    movsd   %xmm12, -768(%rbp)
    jmp     .Ladd_viscosity

.Lflux_FL_SL:
    /* flux = F_L + S_L*(U*_L - U_L) */
    movsd   -1552(%rbp), %xmm0       /* rho_L */
    subsd   %xmm0, %xmm8             /* U*_L[0] - rho_L */
    mulsd   %xmm3, %xmm8             /* S_L * diff */
    addsd   -900(%rbp), %xmm8
    movsd   %xmm8, -800(%rbp)

    movsd   -1552(%rbp), %xmm0
    mulsd   -1544(%rbp), %xmm0       /* rho_L*u_L */
    subsd   %xmm0, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   -892(%rbp), %xmm9
    movsd   %xmm9, -792(%rbp)

    movsd   -1552(%rbp), %xmm0
    mulsd   -1536(%rbp), %xmm0
    subsd   %xmm0, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   -884(%rbp), %xmm10
    movsd   %xmm10, -784(%rbp)

    movsd   -1552(%rbp), %xmm0
    mulsd   -1528(%rbp), %xmm0
    subsd   %xmm0, %xmm11
    mulsd   %xmm3, %xmm11
    addsd   -876(%rbp), %xmm11
    movsd   %xmm11, -776(%rbp)

    /* E_L */
    movsd   -788(%rbp), %xmm0        /* E_L */
    subsd   %xmm0, %xmm12            /* U*_L[4] - E_L */
    mulsd   %xmm3, %xmm12
    addsd   -868(%rbp), %xmm12
    movsd   %xmm12, -768(%rbp)
    jmp     .Ladd_viscosity

.Lflux_FL:
    /* flux = F_L */
    movsd   -900(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)
    movsd   -892(%rbp), %xmm0
    movsd   %xmm0, -792(%rbp)
    movsd   -884(%rbp), %xmm0
    movsd   %xmm0, -784(%rbp)
    movsd   -876(%rbp), %xmm0
    movsd   %xmm0, -776(%rbp)
    movsd   -868(%rbp), %xmm0
    movsd   %xmm0, -768(%rbp)
    jmp     .Ladd_viscosity

.Lriemann_zero:
    /* flux = 0 */
    movsd   c0(%rip), %xmm0
    movl    $5, %ecx
    leaq    -800(%rbp), %rdx
.Lzero_flux:
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    decl    %ecx
    jne     .Lzero_flux
    jmp     .Ladd_viscosity

.Ladd_viscosity:
    /* Artificial viscosity */
    /* nu = C_v * max(u_A - u_B, 0) */
    movsd   -104(%rbp), %xmm0        /* cvisc */
    leaq    -512(%rbp), %rax
    movsd   168(%rax), %xmm1         /* u_A (cell3 u) */
    movsd   224(%rax), %xmm2         /* u_B (cell4 u) */
    subsd   %xmm2, %xmm1
    maxsd   c0(%rip), %xmm1
    mulsd   %xmm0, %xmm1             /* nu in %xmm1 */

    /* Compute E_A, E_B from unreconstructed cells */
    /* cell3 base = -344, cell4 base = -288 */
    movsd   -344(%rbp), %xmm0
    movsd   -336(%rbp), %xmm2
    movsd   -328(%rbp), %xmm3
    movsd   -320(%rbp), %xmm4
    movsd   %xmm2, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm0, %xmm5
    movsd   chalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   -296(%rbp), %xmm5        /* E_A */

    movsd   -288(%rbp), %xmm0
    movsd   -280(%rbp), %xmm2
    movsd   -272(%rbp), %xmm3
    movsd   -264(%rbp), %xmm4
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   chalf(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   -240(%rbp), %xmm6        /* E_B */

    /* mass flux */
    movsd   -344(%rbp), %xmm0
    subsd   -288(%rbp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   -800(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)

    /* x-momentum flux */
    movsd   -344(%rbp), %xmm0
    mulsd   -336(%rbp), %xmm0
    movsd   -288(%rbp), %xmm2
    mulsd   -280(%rbp), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   -792(%rbp), %xmm0
    movsd   %xmm0, -792(%rbp)

    /* energy flux */
    movsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm0
    mulsd   %xmm1, %xmm0
    addsd   -768(%rbp), %xmm0
    movsd   %xmm0, -768(%rbp)

    /* y and z momentum unchanged */

.Lstore_flux:
    /* Store flux to output array */
    movq    %rdi, %rax               /* f */
    imulq   $5, %rax, %rax           /* 5 components per face */
    leaq    (%r12,%rax,8), %rdx      /* flux + 5*f*8 */
    leaq    -800(%rbp), %rax         /* flux components */
    movl    $5, %ecx
.Lstore_flux_loop:
    movsd   (%rax), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decl    %ecx
    jne     .Lstore_flux_loop

    /* ---------------------------------------------------------
     * Next face
     * --------------------------------------------------------- */
    incq    %rdi
    jmp     .Lface_loop

.Lface_done:
    /* Epilogue */
    addq    $8192, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_faceflux, .-spark_faceflux
