/* ni_faceflux.S - complete implementation */
.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $520, %rsp

    /* Save arguments */
    movq %rdi, -8(%rbp)      /* n */
    movq %rsi, -16(%rbp)     /* q */
    movq %rdx, -24(%rbp)     /* shock */
    movl %ecx, -28(%rbp)     /* hybrid */
    movsd %xmm0, -32(%rbp)   /* tiny */
    movsd %xmm1, -40(%rbp)   /* smalldens */
    movsd %xmm2, -48(%rbp)   /* smallpres */
    movsd %xmm3, -56(%rbp)   /* cvisc */
    movq %r8, -64(%rbp)      /* flux */

    /* Load constants */
    movsd .Lconst_eta(%rip), %xmm14
    movsd .Lconst_1e36(%rip), %xmm15
    movsd .Lconst_0p85(%rip), %xmm13
    movsd .Lconst_0p75(%rip), %xmm12
    movsd .Lconst_0p25(%rip), %xmm11
    movsd .Lconst_1p3(%rip), %xmm10
    movsd .Lconst_5p6(%rip), %xmm9
    movsd .Lconst_11p6(%rip), %xmm8
    movsd .Lconst_7p6(%rip), %xmm7
    movsd .Lconst_2p3(%rip), %xmm6
    movsd .Lconst_1p6(%rip), %xmm5
    movsd .Lconst_13p12(%rip), %xmm4
    movsd .Lconst_0p1(%rip), %xmm3
    movsd .Lconst_0p6(%rip), %xmm2
    movsd .Lconst_0p3(%rip), %xmm1
    movsd .Lconst_one(%rip), %xmm0
    movsd %xmm0, -72(%rbp)   /* 1.0 */
    movsd .Lconst_0p10(%rip), %xmm0
    movsd %xmm0, -80(%rbp)   /* 0.10 */
    movsd .Lconst_0p50(%rip), %xmm0
    movsd %xmm0, -88(%rbp)   /* 0.50 */
    movsd .Lconst_4(%rip), %xmm0
    movsd %xmm0, -96(%rbp)   /* 4.0 */
    movsd .Lconst_neg1p6(%rip), %xmm0
    movsd %xmm0, -104(%rbp)  /* -1/6 */
    movsd .Lconst_0p5(%rip), %xmm0
    movsd %xmm0, -112(%rbp)  /* 0.5 */
    movsd .Labs_mask(%rip), %xmm0
    movsd %xmm0, -120(%rbp)  /* abs mask */

    /* Allocate f_array: (n+2) doubles */
    movq -8(%rbp), %rax
    addq $2, %rax
    movq %rax, -128(%rbp)    /* count = n+2 */
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, -136(%rbp)

    /* ---- Flattening loop: for C = -1..n (j = C+1, j = 0..n+1) ---- */
    xorq %r12, %r12          /* j = C+1 */
.Lflatten_loop:
    /* C = j-1 */
    movq %r12, %rax
    subq $1, %rax

    /* Compute Delta p_C = |p_{C+1} - p_{C-1}| */
    /* p_{C+1}: cell (C+1)+3 = j+2, var 4 */
    movq %r12, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movq -16(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    /* p_{C-1}: cell (C-1)+3 = j, var 4 */
    movq %r12, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm2
    andpd %xmm2, %xmm0
    movsd %xmm0, -144(%rbp)  /* Dp */

    /* |p_{C+2}-p_{C-2}|: cell (C+2)+3 = j+3, var 4; cell (C-2)+3 = j-1, var 4 */
    movq %r12, %rcx
    addq $3, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rdx,%rcx,8), %xmm0
    movq %r12, %rcx
    subq $1, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    andpd %xmm2, %xmm0
    maxsd %xmm14, %xmm0     /* max(eta, denom) */
    movsd -144(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -152(%rbp)  /* b_C */

    /* Z_C = Dp / (gamma_C * p_C) */
    /* gamma_C: var 5, cell C+3 = j+2 */
    movq %r12, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    movsd (%rdx,%rcx,8), %xmm0  /* gamma_C */
    movsd 32(%rdx,%rcx,8), %xmm1 /* p_C */
    mulsd %xmm0, %xmm1
    movsd -144(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -160(%rbp) /* Z_C */

    /* a_C = max(0, min(1, (0.85 - b_C)/0.1)) */
    movsd -152(%rbp), %xmm0
    movsd %xmm13, %xmm1
    subsd %xmm0, %xmm1
    divsd -80(%rbp), %xmm1  /* /0.1 */
    movsd -72(%rbp), %xmm0  /* 1.0 */
    minsd %xmm0, %xmm1
    xorps %xmm0, %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -168(%rbp) /* a_C */

    /* Test u_{C+1} < u_C */
    /* u_{C+1}: cell (C+1)+3 = j+3, var 1 */
    movq %r12, %rcx
    addq $3, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rdx,%rcx,8), %xmm0
    /* u_C: cell C+3 = j+2, var 1 */
    movq %r12, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rdx,%rcx,8), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lflatten_skip

    /* f_C = max(a_C, min(1, (0.75 - Z_C)/0.5)) */
    movsd -160(%rbp), %xmm0
    movsd %xmm12, %xmm1
    subsd %xmm0, %xmm1
    divsd -88(%rbp), %xmm1  /* /0.5 */
    movsd -72(%rbp), %xmm0  /* 1.0 */
    minsd %xmm0, %xmm1
    movsd -168(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    jmp .Lflatten_store

.Lflatten_skip:
    movsd -72(%rbp), %xmm1  /* 1.0 */

.Lflatten_store:
    movq -136(%rbp), %rcx
    movsd %xmm1, (%rcx,%r12,8)

    incq %r12
    cmpq -128(%rbp), %r12
    jl .Lflatten_loop

    /* Allocate qplus and qminus: (n+2)*7 doubles each */
    movq -128(%rbp), %rax
    imulq $7, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, -176(%rbp)  /* qplus */
    subq %rax, %rsp
    movq %rsp, -184(%rbp)  /* qminus */

    /* ---- Reconstruction loop for cells C=-1..n (j = C+1, j = 0..n+1) ---- */
    xorq %r12, %r12         /* j */
.Lrecon_loop:
    /* For each variable v = 0..6 */
    xorl %r13d, %r13d
.Lvar_loop:
    /* q_{-2}: cell C-2 = j-3, (C-2)+3 = j, var v */
    movq %r12, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -16(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0  /* qm2 */

    /* q_{-1}: cell C-1 = j-2, (C-1)+3 = j+1 */
    leaq 1(%r12), %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rdx,%rcx,8), %xmm1  /* qm1 */

    /* q_0: cell C = j-1, (C)+3 = j+2 */
    leaq 2(%r12), %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rdx,%rcx,8), %xmm2  /* q0 */

    /* q_1: cell C+1 = j, (C+1)+3 = j+3 */
    leaq 3(%r12), %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rdx,%rcx,8), %xmm3  /* q1 */

    /* q_2: cell C+2 = j+1, (C+2)+3 = j+4 */
    leaq 4(%r12), %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movsd (%rdx,%rcx,8), %xmm4  /* q2 */

    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd %xmm0, %xmm5
    mulsd %xmm10, %xmm5    /* 1/3 */
    movsd %xmm1, %xmm6
    mulsd %xmm7, %xmm6     /* 7/6 */
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm8, %xmm6     /* 11/6 */
    addsd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*q1 */
    movsd %xmm1, %xmm5
    mulsd -104(%rbp), %xmm5  /* -1/6 */
    movsd %xmm2, %xmm6
    mulsd %xmm9, %xmm6     /* 5/6 */
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm10, %xmm6    /* 1/3 */
    addsd %xmm6, %xmm5
    movsd %xmm5, -200(%rbp)

    /* P3 = 1/3*q0 + 5/6*q1 - 1/6*q2 */
    movsd %xmm2, %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd -104(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -208(%rbp)

    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd %xmm0, %xmm5
    mulsd -104(%rbp), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm10, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -216(%rbp)

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*q1 */
    movsd %xmm1, %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm9, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd -104(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, -224(%rbp)

    /* M3 = 11/6*q0 - 7/6*q1 + 1/3*q2 */
    movsd %xmm2, %xmm5
    mulsd %xmm8, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm10, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -232(%rbp)

    /* beta1 = 13/12*(qm2-2qm1+q0)^2 + 1/4*(qm2-4qm1+3q0)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd %xmm4, %xmm5    /* 13/12 */
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd -96(%rbp), %xmm7  /* 4.0 */
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm11, %xmm6  /* 1/4 */
    addsd %xmm6, %xmm5
    movsd %xmm5, -240(%rbp)

    /* beta2 = 13/12*(qm1-2q0+q1)^2 + 1/4*(qm1-q1)^2 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -248(%rbp)

    /* beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -256(%rbp)

    /* tau5 = |beta1 - beta3| */
    movsd -240(%rbp), %xmm5
    movsd -256(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -264(%rbp)

    /* alpha1+ = 0.1 * (1 + tau5/(beta1+1e-36)) */
    movsd -240(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6  /* 1.0 */
    mulsd %xmm3, %xmm6     /* 0.1 */
    movsd %xmm6, -272(%rbp)

    /* alpha2+ = 0.6 * (1 + tau5/(beta2+1e-36)) */
    movsd -248(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6
    mulsd %xmm2, %xmm6     /* 0.6 */
    movsd %xmm6, -280(%rbp)

    /* alpha3+ = 0.3 * (1 + tau5/(beta3+1e-36)) */
    movsd -256(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6
    mulsd %xmm1, %xmm6     /* 0.3 */
    movsd %xmm6, -288(%rbp)

    /* sum+ = alpha1+ + alpha2+ + alpha3+ */
    movsd -272(%rbp), %xmm5
    addsd -280(%rbp), %xmm5
    addsd -288(%rbp), %xmm5
    movsd %xmm5, -296(%rbp)

    /* qplus = f_C * (sum_k (alpha_k+/sum+) * P_k) + (1-f_C)*q0 */
    movsd -272(%rbp), %xmm5
    divsd -296(%rbp), %xmm5
    mulsd -192(%rbp), %xmm5  /* P1 */
    movsd -280(%rbp), %xmm6
    divsd -296(%rbp), %xmm6
    mulsd -200(%rbp), %xmm6  /* P2 */
    addsd %xmm6, %xmm5
    movsd -288(%rbp), %xmm6
    divsd -296(%rbp), %xmm6
    mulsd -208(%rbp), %xmm6  /* P3 */
    addsd %xmm6, %xmm5

    movq -136(%rbp), %rcx
    movsd (%rcx,%r12,8), %xmm6  /* f_C */
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm7      /* q0 */
    movsd %xmm2, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7      /* qplus */

    /* Store qplus[7*j+v] = qplus */
    movq -176(%rbp), %rcx
    movq %r12, %rbx
    imulq $7, %rbx
    addq %r13, %rbx
    movsd %xmm7, (%rcx,%rbx,8)

    /* alpha1- = 0.3 * (1 + tau5/(beta1+1e-36)) */
    movsd -240(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6
    mulsd %xmm1, %xmm6     /* 0.3 */
    movsd %xmm6, -304(%rbp)

    /* alpha2- = 0.6 * (1 + tau5/(beta2+1e-36)) */
    movsd -248(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6
    mulsd %xmm2, %xmm6     /* 0.6 */
    movsd %xmm6, -312(%rbp)

    /* alpha3- = 0.1 * (1 + tau5/(beta3+1e-36)) */
    movsd -256(%rbp), %xmm5
    addsd %xmm15, %xmm5
    movsd -264(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd -72(%rbp), %xmm6
    mulsd %xmm3, %xmm6     /* 0.1 */
    movsd %xmm6, -320(%rbp)

    /* sum- = alpha1- + alpha2- + alpha3- */
    movsd -304(%rbp), %xmm5
    addsd -312(%rbp), %xmm5
    addsd -320(%rbp), %xmm5
    movsd %xmm5, -328(%rbp)

    /* qminus = f_C * (sum_k (alpha_k-/sum-) * M_k) + (1-f_C)*q0 */
    movsd -304(%rbp), %xmm5
    divsd -328(%rbp), %xmm5
    mulsd -216(%rbp), %xmm5  /* M1 */
    movsd -312(%rbp), %xmm6
    divsd -328(%rbp), %xmm6
    mulsd -224(%rbp), %xmm6  /* M2 */
    addsd %xmm6, %xmm5
    movsd -320(%rbp), %xmm6
    divsd -328(%rbp), %xmm6
    mulsd -232(%rbp), %xmm6  /* M3 */
    addsd %xmm6, %xmm5

    movq -136(%rbp), %rcx
    movsd (%rcx,%r12,8), %xmm6  /* f_C */
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7

    movq -184(%rbp), %rcx
    movq %r12, %rbx
    imulq $7, %rbx
    addq %r13, %rbx
    movsd %xmm7, (%rcx,%rbx,8)

    incq %r13
    cmpq $7, %r13
    jl .Lvar_loop

    incq %r12
    cmpq -128(%rbp), %r12
    jl .Lrecon_loop

    /* ---- Face flux computation for f = 0..n ---- */
    xorq %r12, %r12         /* f */
.Lface_loop:
    /* A = f-1, B = f */
    movq %r12, %rax
    subq $1, %rax           /* A = f-1 */
    movq %r12, %rbx         /* B = f */

    /* Monotonicity check for both cells A and B, all 7 variables */
    xorl %r13d, %r13d
.Lmono_var_loop:
    /* Cell A */
    movq %rax, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -176(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0  /* q+_A */
    movq -184(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1  /* q-_A */
    /* q0_A: cell A+3 = f+2, var v */
    movq %r12, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -16(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm2

    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    xorps %xmm3, %xmm3
    ucomisd %xmm3, %xmm4
    ja .Lmono_B

    movq %rax, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -176(%rbp), %rdx
    movsd %xmm2, (%rdx,%rcx,8)
    movq -184(%rbp), %rdx
    movsd %xmm2, (%rdx,%rcx,8)

.Lmono_B:
    /* Cell B */
    movq %rbx, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -176(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0  /* q+_B */
    movq -184(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1  /* q-_B */
    /* q0_B: cell B+3 = f+3, var v */
    movq %r12, %rcx
    addq $3, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -16(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm2

    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4
    xorps %xmm3, %xmm3
    ucomisd %xmm3, %xmm4
    ja .Lmono_next

    movq %rbx, %rcx
    imulq $7, %rcx
    addq %r13, %rcx
    movq -176(%rbp), %rdx
    movsd %xmm2, (%rdx,%rcx,8)
    movq -184(%rbp), %rdx
    movsd %xmm2, (%rdx,%rcx,8)

.Lmono_next:
    incq %r13
    cmpq $7, %r13
    jl .Lmono_var_loop

    /* Load V_L from Q+_A, V_R from Q-_B */
    movq %rax, %rcx
    imulq $7, %rcx
    movq -176(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0   /* rho_L raw */
    movsd 8(%rdx,%rcx,8), %xmm1  /* u_L */
    movsd 16(%rdx,%rcx,8), %xmm2 /* v_L */
    movsd 24(%rdx,%rcx,8), %xmm3 /* w_L */
    movsd 32(%rdx,%rcx,8), %xmm4 /* p_L raw */
    movsd 40(%rdx,%rcx,8), %xmm5 /* gamma_L */
    movsd 48(%rdx,%rcx,8), %xmm6 /* eps_L */

    movq %rbx, %rcx
    imulq $7, %rcx
    movq -184(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm7   /* rho_R raw */
    movsd 8(%rdx,%rcx,8), %xmm8  /* u_R */
    movsd 16(%rdx,%rcx,8), %xmm9 /* v_R */
    movsd 24(%rdx,%rcx,8), %xmm10/* w_R */
    movsd 32(%rdx,%rcx,8), %xmm11/* p_R raw */
    movsd 40(%rdx,%rcx,8), %xmm12/* gamma_R */
    movsd 48(%rdx,%rcx,8), %xmm13/* eps_R */

    /* Apply floors */
    movsd -40(%rbp), %xmm14   /* smalldens */
    maxsd %xmm14, %xmm0
    movsd %xmm0, -336(%rbp)   /* rho_L */
    maxsd %xmm14, %xmm7
    movsd %xmm7, -344(%rbp)   /* rho_R */

    movsd -48(%rbp), %xmm14   /* smallpres */
    maxsd %xmm14, %xmm4
    movsd %xmm4, -352(%rbp)   /* p_L */
    maxsd %xmm14, %xmm11
    movsd %xmm11, -360(%rbp)  /* p_R */

    /* Check tiny condition */
    movsd -32(%rbp), %xmm14   /* tiny */
    movsd -336(%rbp), %xmm15
    xorps %xmm0, %xmm0
    ucomisd %xmm0, %xmm15
    jbe .Lcheck_pL
    ucomisd %xmm14, %xmm15
    jb .Lzero_flux
.Lcheck_pL:
    movsd -344(%rbp), %xmm15
    ucomisd %xmm0, %xmm15
    jbe .Lcheck_pR
    ucomisd %xmm14, %xmm15
    jb .Lzero_flux
.Lcheck_pR:
    movsd -352(%rbp), %xmm15
    ucomisd %xmm0, %xmm15
    jbe .Lcheck_pR2
    ucomisd %xmm14, %xmm15
    jb .Lzero_flux
.Lcheck_pR2:
    movsd -360(%rbp), %xmm15
    ucomisd %xmm0, %xmm15
    jbe .Ldo_riemann
    ucomisd %xmm14, %xmm15
    jb .Lzero_flux

.Ldo_riemann:
    /* Sound speeds */
    /* a_L = sqrt(gamma_L * p_L / rho_L) */
    movsd %xmm5, %xmm14
    mulsd -352(%rbp), %xmm14
    divsd -336(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    /* a_R = sqrt(gamma_R * p_R / rho_R) */
    movsd %xmm12, %xmm15
    mulsd -360(%rbp), %xmm15
    divsd -344(%rbp), %xmm15
    sqrtsd %xmm15, %xmm15

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)  /* S_L */

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movsd %xmm1, %xmm0
    addsd %xmm14, %xmm0
    movsd %xmm8, %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -376(%rbp)  /* S_R */

    /* E_L = 0.5*rho_L*(u_L^2+v_L^2+w_L^2) + eps_L */
    movsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm3, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    mulsd -336(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0  /* 0.5 */
    addsd %xmm6, %xmm0
    movsd %xmm0, -384(%rbp)  /* E_L */

    /* E_R = 0.5*rho_R*(u_R^2+v_R^2+w_R^2) + eps_R */
    movsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm10, %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    mulsd -344(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    addsd %xmm13, %xmm0
    movsd %xmm0, -392(%rbp)  /* E_R */

    /* q* = (rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R) /
           (rho_R*(S_R-u_R) - rho_L*(S_L-u_L)) */
    /* Compute numerator */
    movsd -376(%rbp), %xmm0
    subsd %xmm8, %xmm0
    mulsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd -368(%rbp), %xmm1
    subsd %xmm1, %xmm1     /* placeholder - will be fixed below */

    /* Reload u_L from memory */
    movq %rax, %rcx
    imulq $7, %rcx
    movq -176(%rbp), %rdx
    movsd 8(%rdx,%rcx,8), %xmm1  /* u_L */
    movsd -368(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd -336(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    addsd -352(%rbp), %xmm0
    subsd -360(%rbp), %xmm0
    movsd %xmm0, -400(%rbp) /* numerator */

    /* Compute denominator */
    movsd -376(%rbp), %xmm0
    subsd %xmm8, %xmm0
    mulsd -344(%rbp), %xmm0
    movsd -368(%rbp), %xmm1
    subsd %xmm8, %xmm1
    mulsd -336(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -408(%rbp) /* denominator */

    /* q* = numerator / denominator */
    movsd -400(%rbp), %xmm0
    divsd -408(%rbp), %xmm0
    movsd %xmm0, -416(%rbp) /* q* */

    /* p* = rho_L * (S_L - u_L) * (q* - u_L) + p_L */
    movq %rax, %rcx
    imulq $7, %rcx
    movq -176(%rbp), %rdx
    movsd 8(%rdx,%rcx,8), %xmm1  /* u_L */
    movsd -368(%rbp), %xmm0
    subsd %xmm1, %xmm0
    mulsd -336(%rbp), %xmm0
    movsd -416(%rbp), %xmm2
    subsd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    addsd -352(%rbp), %xmm0
    movsd %xmm0, -424(%rbp) /* p* */

    /* Ahora compute wave speeds */
    movsd -368(%rbp), %xmm0
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Luse_FL

    /* S_L < 0, check q* >= 0 */
    movsd -416(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Luse_FLS

    /* S_L < 0, q* < 0, check S_R >= 0 */
    movsd -376(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Luse_FRS

    /* Otherwise F_R */
    jmp .Luse_FR

.Luse_FL:
    /* F^R = F_L */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    /* Load u_L */
    movq %rax, %rsi
    imulq $7, %rsi
    movq -176(%rbp), %rdi
    movsd 8(%rdi,%rsi,8), %xmm1
    /* rho_L*u_L */
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    /* rho_L*u_L^2 + p_L */
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -352(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)
    /* rho_L*u_L*v_L */
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd 16(%rdi,%rsi,8), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)
    /* rho_L*u_L*w_L */
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd 24(%rdi,%rsi,8), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)
    /* (E_L+p_L)*u_L */
    movsd -384(%rbp), %xmm0
    addsd -352(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lafter_Riemann

.Luse_FLS:
    /* F^R = F_L + S_L*(U*_L - U_L) */
    /* Compute N_L = S_L - u_L, D_L = S_L - q* */
    movq %rax, %rcx
    imulq $7, %rcx
    movq -176(%rbp), %rdx
    movsd 8(%rdx,%rcx,8), %xmm1
    movsd -368(%rbp), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, -432(%rbp) /* N_L */
    movsd -368(%rbp), %xmm0
    subsd -416(%rbp), %xmm0
    movsd %xmm0, -440(%rbp) /* D_L */

    /* rho*_L = rho_L * N_L / D_L */
    movsd -336(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    divsd -440(%rbp), %xmm0
    movsd %xmm0, -448(%rbp) /* rho*_L */

    /* U*_L components */
    movsd -448(%rbp), %xmm0
    movsd %xmm0, -456(%rbp) /* U0 */
    mulsd -416(%rbp), %xmm0
    movsd %xmm0, -464(%rbp) /* U1 */
    movsd -448(%rbp), %xmm0
    movsd 16(%rdx,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -472(%rbp) /* U2 */
    movsd -448(%rbp), %xmm0
    movsd 24(%rdx,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -480(%rbp) /* U3 */
    /* U4 = (E_L*N_L + p*q* - p_L*u_L)/D_L */
    movsd -384(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    movsd -424(%rbp), %xmm1
    mulsd -416(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -352(%rbp), %xmm1
    movsd 8(%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    divsd -440(%rbp), %xmm0
    movsd %xmm0, -488(%rbp) /* U4 */

    /* Write flux */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    /* comp 0: F_L[0] + S_L*(U0 - rho_L) */
    movq %rax, %rsi
    imulq $7, %rsi
    movq -176(%rbp), %rdi
    movsd 8(%rdi,%rsi,8), %xmm2 /* u_L */
    movsd -336(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd -456(%rbp), %xmm1
    subsd -336(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)

    /* comp 1 */
    movsd -336(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm0
    addsd -352(%rbp), %xmm0
    movsd -464(%rbp), %xmm1
    movsd -336(%rbp), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    mulsd -368(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)

    /* comp 2 */
    movsd -336(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 16(%rdi,%rsi,8), %xmm3
    mulsd %xmm3, %xmm0
    movsd -472(%rbp), %xmm1
    movsd -336(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    mulsd -368(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)

    /* comp 3 */
    movsd -336(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd 24(%rdi,%rsi,8), %xmm3
    mulsd %xmm3, %xmm0
    movsd -480(%rbp), %xmm1
    movsd -336(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    subsd %xmm4, %xmm1
    mulsd -368(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)

    /* comp 4 */
    movsd -384(%rbp), %xmm0
    addsd -352(%rbp), %xmm0
    mulsd %xmm2, %xmm0
    movsd -488(%rbp), %xmm1
    subsd -384(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lafter_Riemann

.Luse_FRS:
    /* F^R = F_R + S_R*(U*_R - U_R) */
    /* N_R = S_R - u_R, D_R = S_R - q* */
    movsd -376(%rbp), %xmm0
    subsd %xmm8, %xmm0
    movsd %xmm0, -432(%rbp) /* N_R */
    movsd -376(%rbp), %xmm0
    subsd -416(%rbp), %xmm0
    movsd %xmm0, -440(%rbp) /* D_R */

    /* rho*_R = rho_R * N_R / D_R */
    movsd -344(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    divsd -440(%rbp), %xmm0
    movsd %xmm0, -448(%rbp) /* rho*_R */

    /* U*_R components */
    movsd -448(%rbp), %xmm0
    movsd %xmm0, -456(%rbp) /* U0 */
    mulsd -416(%rbp), %xmm0
    movsd %xmm0, -464(%rbp) /* U1 */
    movsd -448(%rbp), %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, -472(%rbp) /* U2 */
    movsd -448(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, -480(%rbp) /* U3 */
    /* U4 = (E_R*N_R + p*q* - p_R*u_R)/D_R */
    movsd -392(%rbp), %xmm0
    mulsd -432(%rbp), %xmm0
    movsd -424(%rbp), %xmm1
    mulsd -416(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd -360(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    divsd -440(%rbp), %xmm0
    movsd %xmm0, -488(%rbp) /* U4 */

    /* Write flux */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    /* comp 0 */
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd -456(%rbp), %xmm1
    subsd -344(%rbp), %xmm1
    mulsd -376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)

    /* comp 1 */
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    addsd -360(%rbp), %xmm0
    movsd -464(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    subsd %xmm3, %xmm1
    mulsd -376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)

    /* comp 2 */
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd -472(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm9, %xmm3
    subsd %xmm3, %xmm1
    mulsd -376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)

    /* comp 3 */
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd -480(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm10, %xmm3
    subsd %xmm3, %xmm1
    mulsd -376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)

    /* comp 4 */
    movsd -392(%rbp), %xmm0
    addsd -360(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd -488(%rbp), %xmm1
    subsd -392(%rbp), %xmm1
    mulsd -376(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lafter_Riemann

.Luse_FR:
    /* F^R = F_R */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    addsd -360(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)
    movsd -392(%rbp), %xmm0
    addsd -360(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lafter_Riemann

.Lafter_Riemann:
    /* Hybrid modification */
    movl -28(%rbp), %eax
    testl %eax, %eax
    je .Lno_hybrid
    /* Check shock_A or shock_B */
    movq -24(%rbp), %rcx
    movq %r12, %rdx
    addq $1, %rdx
    movq (%rcx,%rdx,8), %rax  /* shock[f] = shock_B */
    testq %rax, %rax
    jne .Lhybrid_on
    movq %r12, %rdx
    subq $1, %rdx
    addq $1, %rdx
    movq (%rcx,%rdx,8), %rax  /* shock[f-1] */
    testq %rax, %rax
    jne .Lhybrid_on
    jmp .Lno_hybrid

.Lhybrid_on:
    /* Hybrid flux */
    movsd -368(%rbp), %xmm0
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lhybrid_FL
    movsd -376(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lhybrid_FR
    jmp .Lhybrid_middle

.Lhybrid_FL:
    /* Write F_L */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    movq %rax, %rsi
    imulq $7, %rsi
    movq -176(%rbp), %rdi
    movsd 8(%rdi,%rsi,8), %xmm1
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    mulsd %xmm1, %xmm0
    addsd -352(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd 16(%rdi,%rsi,8), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)
    movsd -336(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd 24(%rdi,%rsi,8), %xmm2
    mulsd %xmm2, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)
    movsd -384(%rbp), %xmm0
    addsd -352(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lno_hybrid

.Lhybrid_FR:
    /* Write F_R */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm8, %xmm0
    addsd -360(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)
    movsd -344(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)
    movsd -392(%rbp), %xmm0
    addsd -360(%rbp), %xmm0
    mulsd %xmm8, %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lno_hybrid

.Lhybrid_middle:
    /* F^R = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L)) / (S_R-S_L) */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    movsd -376(%rbp), %xmm0
    subsd -368(%rbp), %xmm0
    movsd %xmm0, -496(%rbp) /* S_R-S_L */

    /* comp 0 */
    movsd -376(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    movq %rax, %rsi
    imulq $7, %rsi
    movq -176(%rbp), %rdi
    movsd 8(%rdi,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    subsd -336(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    divsd -496(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rdx,8)

    /* comp 1 */
    movsd -376(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    addsd -352(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm8, %xmm3
    addsd -360(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    movsd -336(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    divsd -496(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rdx,8)

    /* comp 2 */
    movsd -376(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm2, %xmm1
    movsd 16(%rdi,%rsi,8), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm9, %xmm3
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm9, %xmm3
    movsd -336(%rbp), %xmm4
    movsd 16(%rdi,%rsi,8), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    divsd -496(%rbp), %xmm0
    movsd %xmm0, 16(%rcx,%rdx,8)

    /* comp 3 */
    movsd -376(%rbp), %xmm0
    movsd -336(%rbp), %xmm1
    mulsd %xmm2, %xmm1
    movsd 24(%rdi,%rsi,8), %xmm3
    mulsd %xmm3, %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm10, %xmm3
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    movsd -344(%rbp), %xmm3
    mulsd %xmm10, %xmm3
    movsd -336(%rbp), %xmm4
    movsd 24(%rdi,%rsi,8), %xmm5
    mulsd %xmm5, %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    divsd -496(%rbp), %xmm0
    movsd %xmm0, 24(%rcx,%rdx,8)

    /* comp 4 */
    movsd -376(%rbp), %xmm0
    movsd -384(%rbp), %xmm1
    addsd -352(%rbp), %xmm1
    mulsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -368(%rbp), %xmm1
    movsd -392(%rbp), %xmm3
    addsd -360(%rbp), %xmm3
    mulsd %xmm8, %xmm3
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    movsd -376(%rbp), %xmm1
    mulsd -368(%rbp), %xmm1
    movsd -392(%rbp), %xmm3
    subsd -384(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    divsd -496(%rbp), %xmm0
    movsd %xmm0, 32(%rcx,%rdx,8)
    jmp .Lno_hybrid

.Lno_hybrid:
    /* Artificial viscosity */
    /* nu = cvisc * max(u_A - u_B, 0) */
    movq %r12, %rax
    subq $1, %rax
    movq %r12, %rbx
    movq %rax, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movq -16(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    movq %rbx, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%rdx,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -504(%rbp) /* nu */

    /* Compute W_A and W_B from unreconstructed cells */
    movq %rax, %rcx
    imulq $7, %rcx
    movsd (%rdx,%rcx,8), %xmm0  /* rho_A */
    movsd 8(%rdx,%rcx,8), %xmm1 /* u_A */
    movsd 16(%rdx,%rcx,8), %xmm2 /* v_A */
    movsd 24(%rdx,%rcx,8), %xmm3 /* w_A */
    movsd 48(%rdx,%rcx,8), %xmm4 /* eps_A */

    movq %rbx, %rcx
    imulq $7, %rcx
    movsd (%rdx,%rcx,8), %xmm5  /* rho_B */
    movsd 8(%rdx,%rcx,8), %xmm6 /* u_B */
    movsd 16(%rdx,%rcx,8), %xmm7 /* v_B */
    movsd 24(%rdx,%rcx,8), %xmm8 /* w_B */
    movsd 48(%rdx,%rcx,8), %xmm9 /* eps_B */

    /* E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2)+eps_A */
    movsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm2, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm0, %xmm10
    mulsd -112(%rbp), %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, -512(%rbp) /* E_A */

    /* E_B = 0.5*rho_B*(u_B^2+v_B^2+w_B^2)+eps_B */
    movsd %xmm6, %xmm10
    mulsd %xmm6, %xmm10
    movsd %xmm7, %xmm11
    mulsd %xmm7, %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm8, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm5, %xmm10
    mulsd -112(%rbp), %xmm10
    addsd %xmm9, %xmm10
    movsd %xmm10, -520(%rbp) /* E_B */

    /* Apply viscosity: F^v = F^R + nu*(W_A - W_B) */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    movsd -504(%rbp), %xmm10

    /* comp 0 */
    movsd %xmm0, %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    movsd (%rcx,%rdx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, (%rcx,%rdx,8)

    /* comp 1 */
    movsd %xmm0, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm5, %xmm12
    mulsd %xmm6, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    movsd 8(%rcx,%rdx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 8(%rcx,%rdx,8)

    /* comp 2 */
    movsd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    movsd 16(%rcx,%rdx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 16(%rcx,%rdx,8)

    /* comp 3 */
    movsd %xmm0, %xmm11
    mulsd %xmm3, %xmm11
    movsd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    movsd 24(%rcx,%rdx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 24(%rcx,%rdx,8)

    /* comp 4 */
    movsd -512(%rbp), %xmm11
    subsd -520(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    movsd 32(%rcx,%rdx,8), %xmm12
    addsd %xmm11, %xmm12
    movsd %xmm12, 32(%rcx,%rdx,8)

    jmp .Lface_end

.Lzero_flux:
    /* Write zeros */
    movq -64(%rbp), %rcx
    movq %r12, %rdx
    imulq $5, %rdx
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    movsd %xmm0, 8(%rcx,%rdx,8)
    movsd %xmm0, 16(%rcx,%rdx,8)
    movsd %xmm0, 24(%rcx,%rdx,8)
    movsd %xmm0, 32(%rcx,%rdx,8)

.Lface_end:
    incq %r12
    cmpq -8(%rbp), %r12
    jl .Lface_loop

    /* Return */
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
.Lconst_eta:      .double 1e-99
.Lconst_1e36:     .double 1e-36
.Lconst_0p85:     .double 0.85
.Lconst_0p75:     .double 0.75
.Lconst_0p25:     .double 0.25
.Lconst_1p3:      .double 0.3333333333333333
.Lconst_5p6:      .double 0.8333333333333334
.Lconst_11p6:     .double 1.8333333333333333
.Lconst_7p6:      .double 1.1666666666666667
.Lconst_2p3:      .double 0.6666666666666666
.Lconst_1p6:      .double 0.16666666666666666
.Lconst_13p12:    .double 1.0833333333333333
.Lconst_0p1:      .double 0.1
.Lconst_0p6:      .double 0.6
.Lconst_0p3:      .double 0.3
.Lconst_one:      .double 1.0
.Lconst_0p10:     .double 0.10
.Lconst_0p50:     .double 0.50
.Lconst_4:        .double 4.0
.Lconst_neg1p6:   .double -0.16666666666666666
.Lconst_0p5:      .double 0.5
.Labs_mask:       .quad 0x7fffffffffffffff
                  .quad 0x7fffffffffffffff
