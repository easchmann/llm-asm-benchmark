    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

    /* Fixed-frame slots.  Reconstruction and face slots may overlap. */
    .equ REC_PTR,   -48

    .equ Q_M2,      -64
    .equ Q_M1,      -72
    .equ Q_0,       -80
    .equ Q_1,       -88
    .equ Q_2,       -96
    .equ P_1,      -104
    .equ P_2,      -112
    .equ P_3,      -120
    .equ M_1,      -128
    .equ M_2,      -136
    .equ M_3,      -144
    .equ BETA_1,   -152
    .equ BETA_2,   -160
    .equ BETA_3,   -168
    .equ TAU_5,    -176
    .equ T_1,      -184
    .equ T_2,      -192
    .equ T_3,      -200
    .equ DEN_P,    -208
    .equ DEN_M,    -216

    .equ L_RHO,     -64
    .equ L_U,       -72
    .equ L_V,       -80
    .equ L_W,       -88
    .equ L_P,       -96
    .equ L_GAMMA,  -104
    .equ L_EPS,    -112
    .equ R_RHO,    -120
    .equ R_U,      -128
    .equ R_V,      -136
    .equ R_W,      -144
    .equ R_P,      -152
    .equ R_GAMMA,  -160
    .equ R_EPS,    -168
    .equ C_L,      -176
    .equ C_R,      -184
    .equ S_L,      -192
    .equ S_R,      -200
    .equ Q_STAR,   -208
    .equ P_STAR,   -216
    .equ E_L,      -224
    .equ E_R,      -232
    .equ NU,       -240

    /* Five-double arrays, components 0 through 4. */
    .equ U_L,      -288
    .equ U_R,      -328
    .equ F_L,      -368
    .equ F_R,      -408
    .equ U_STAR,   -448
    .equ R_STAR,   -464

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12             /* n */
    movq %rsi, %r13             /* q */
    movq %rdx, %r14             /* shock */
    movq %rcx, %rbx             /* hybrid */
    movq %r8,  %r15             /* flux */

    movsd %xmm0, %xmm12         /* tiny */
    movsd %xmm1, %xmm13         /* smalldens */
    movsd %xmm2, %xmm14         /* smallpres */
    movsd %xmm3, %xmm15         /* cvisc */
    movapd .LC_abs_mask(%rip), %xmm11

    subq $512, %rsp

    /*
     * Reconstructed cells C=-1..n.  Each record contains seven Q+
     * values followed by seven Q- values, for 112 bytes per record.
     */
    leaq 2(%r12), %rax
    imulq $112, %rax, %rax
    addq $15, %rax
    andq $-16, %rax
    subq %rax, %rsp
    movq %rsp, REC_PTR(%rbp)

    movq $-1, %rcx              /* C */

.Lcell_loop:
    /* f_C = min(f~_{C-1}, f~_C, f~_{C+1}). */
    movsd .LC_one(%rip), %xmm10
    leaq -1(%rcx), %r8
    leaq 2(%rcx), %r9

.Lflatten_loop:
    movq %r8, %rax
    addq $4, %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %rdi      /* primitive record for cell j */

    /* Delta p_j = |p_{j+1}-p_{j-1}|. */
    movsd 88(%rdi), %xmm0
    subsd -24(%rdi), %xmm0
    movapd %xmm0, %xmm1
    andpd %xmm11, %xmm1

    /* b_j = Delta p_j / max(eta, |p_{j+2}-p_{j-2}|). */
    movsd 144(%rdi), %xmm2
    subsd -80(%rdi), %xmm2
    andpd %xmm11, %xmm2
    maxsd .LC_eta(%rip), %xmm2
    movapd %xmm1, %xmm3
    divsd %xmm2, %xmm3

    /* Z_j = Delta p_j / (gamma_j p_j). */
    movsd 40(%rdi), %xmm2
    mulsd 32(%rdi), %xmm2
    movapd %xmm1, %xmm4
    divsd %xmm2, %xmm4

    /* a_j = max(0,min(1,(0.85-b_j)/0.1)). */
    movsd .LC_085(%rip), %xmm5
    subsd %xmm3, %xmm5
    divsd .LC_point1(%rip), %xmm5
    minsd .LC_one(%rip), %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5

    /* The pressure-based modification applies only in compression. */
    movsd 64(%rdi), %xmm6       /* u_{j+1} */
    ucomisd -48(%rdi), %xmm6    /* compare with u_{j-1} */
    jb .Lflatten_compressed

    movsd .LC_one(%rip), %xmm0
    jmp .Lflatten_have_value

.Lflatten_compressed:
    movsd .LC_075(%rip), %xmm6
    subsd %xmm4, %xmm6
    divsd .LC_half(%rip), %xmm6
    minsd .LC_one(%rip), %xmm6
    maxsd %xmm6, %xmm5
    movapd %xmm5, %xmm0

.Lflatten_have_value:
    minsd %xmm0, %xmm10
    incq %r8
    cmpq %r9, %r8
    jl .Lflatten_loop

    /* Center primitive record and output reconstruction record. */
    leaq 4(%rcx), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %rdi

    movq REC_PTR(%rbp), %r11
    leaq 1(%rcx), %rax
    imulq $112, %rax, %rax
    addq %rax, %r11

    xorl %r10d, %r10d           /* variable byte offset: 0,8,...,48 */

.Lvariable_loop:
    movsd -112(%rdi,%r10,1), %xmm0
    movsd %xmm0, Q_M2(%rbp)
    movsd -56(%rdi,%r10,1), %xmm0
    movsd %xmm0, Q_M1(%rbp)
    movsd 0(%rdi,%r10,1), %xmm0
    movsd %xmm0, Q_0(%rbp)
    movsd 56(%rdi,%r10,1), %xmm0
    movsd %xmm0, Q_1(%rbp)
    movsd 112(%rdi,%r10,1), %xmm0
    movsd %xmm0, Q_2(%rbp)

    /* P1 = (1/3)q_-2 - (7/6)q_-1 + (11/6)q_0. */
    movsd Q_M2(%rbp), %xmm0
    mulsd .LC_third(%rip), %xmm0
    movsd Q_M1(%rbp), %xmm1
    mulsd .LC_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd Q_0(%rbp), %xmm1
    mulsd .LC_11_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, P_1(%rbp)

    /* P2 = -(1/6)q_-1 + (5/6)q_0 + (1/3)q_1. */
    movsd Q_0(%rbp), %xmm0
    mulsd .LC_5_6(%rip), %xmm0
    movsd Q_1(%rbp), %xmm1
    mulsd .LC_third(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd Q_M1(%rbp), %xmm1
    mulsd .LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, P_2(%rbp)

    /* P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2. */
    movsd Q_0(%rbp), %xmm0
    mulsd .LC_third(%rip), %xmm0
    movsd Q_1(%rbp), %xmm1
    mulsd .LC_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd Q_2(%rbp), %xmm1
    mulsd .LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, P_3(%rbp)

    /* M1 = -(1/6)q_-2 + (5/6)q_-1 + (1/3)q_0. */
    movsd Q_M1(%rbp), %xmm0
    mulsd .LC_5_6(%rip), %xmm0
    movsd Q_0(%rbp), %xmm1
    mulsd .LC_third(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd Q_M2(%rbp), %xmm1
    mulsd .LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, M_1(%rbp)

    /* M2 = (1/3)q_-1 + (5/6)q_0 - (1/6)q_1. */
    movsd Q_M1(%rbp), %xmm0
    mulsd .LC_third(%rip), %xmm0
    movsd Q_0(%rbp), %xmm1
    mulsd .LC_5_6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd Q_1(%rbp), %xmm1
    mulsd .LC_1_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, M_2(%rbp)

    /* M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2. */
    movsd Q_0(%rbp), %xmm0
    mulsd .LC_11_6(%rip), %xmm0
    movsd Q_2(%rbp), %xmm1
    mulsd .LC_third(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd Q_1(%rbp), %xmm1
    mulsd .LC_7_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, M_3(%rbp)

    /* beta1. */
    movsd Q_M2(%rbp), %xmm0
    movsd Q_M1(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd Q_0(%rbp), %xmm0
    movapd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .LC_13_12(%rip), %xmm1

    movsd Q_M2(%rbp), %xmm2
    movsd Q_M1(%rbp), %xmm3
    mulsd .LC_four(%rip), %xmm3
    subsd %xmm3, %xmm2
    movsd Q_0(%rbp), %xmm3
    mulsd .LC_three(%rip), %xmm3
    addsd %xmm3, %xmm2
    mulsd %xmm2, %xmm2
    mulsd .LC_quarter(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, BETA_1(%rbp)

    /* beta2. */
    movsd Q_M1(%rbp), %xmm0
    movsd Q_0(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd Q_1(%rbp), %xmm0
    movapd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .LC_13_12(%rip), %xmm1

    movsd Q_M1(%rbp), %xmm2
    subsd Q_1(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    mulsd .LC_quarter(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, BETA_2(%rbp)

    /* beta3. */
    movsd Q_0(%rbp), %xmm0
    movsd Q_1(%rbp), %xmm1
    addsd %xmm1, %xmm1
    subsd %xmm1, %xmm0
    addsd Q_2(%rbp), %xmm0
    movapd %xmm0, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .LC_13_12(%rip), %xmm1

    movsd Q_0(%rbp), %xmm2
    mulsd .LC_three(%rip), %xmm2
    movsd Q_1(%rbp), %xmm3
    mulsd .LC_four(%rip), %xmm3
    subsd %xmm3, %xmm2
    addsd Q_2(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    mulsd .LC_quarter(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, BETA_3(%rbp)

    /* tau5 = |beta1-beta3|. */
    movsd BETA_1(%rbp), %xmm0
    subsd BETA_3(%rbp), %xmm0
    andpd %xmm11, %xmm0
    movsd %xmm0, TAU_5(%rbp)

    /* t_k = 1 + tau5/(beta_k+1e-36). */
    movsd BETA_1(%rbp), %xmm0
    addsd .LC_weno_eps(%rip), %xmm0
    movsd TAU_5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .LC_one(%rip), %xmm1
    movsd %xmm1, T_1(%rbp)

    movsd BETA_2(%rbp), %xmm0
    addsd .LC_weno_eps(%rip), %xmm0
    movsd TAU_5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .LC_one(%rip), %xmm1
    movsd %xmm1, T_2(%rbp)

    movsd BETA_3(%rbp), %xmm0
    addsd .LC_weno_eps(%rip), %xmm0
    movsd TAU_5(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd .LC_one(%rip), %xmm1
    movsd %xmm1, T_3(%rbp)

    /* Alpha sums for g+ = (0.1,0.6,0.3), g- = (0.3,0.6,0.1). */
    movsd T_1(%rbp), %xmm0
    mulsd .LC_point1(%rip), %xmm0
    movsd T_2(%rbp), %xmm1
    mulsd .LC_point6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd T_3(%rbp), %xmm1
    mulsd .LC_point3(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, DEN_P(%rbp)

    movsd T_1(%rbp), %xmm0
    mulsd .LC_point3(%rip), %xmm0
    movsd T_2(%rbp), %xmm1
    mulsd .LC_point6(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd T_3(%rbp), %xmm1
    mulsd .LC_point1(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, DEN_M(%rbp)

    /* Sum omega+_k P_k. */
    movsd T_1(%rbp), %xmm0
    mulsd .LC_point1(%rip), %xmm0
    divsd DEN_P(%rbp), %xmm0
    mulsd P_1(%rbp), %xmm0

    movsd T_2(%rbp), %xmm1
    mulsd .LC_point6(%rip), %xmm1
    divsd DEN_P(%rbp), %xmm1
    mulsd P_2(%rbp), %xmm1
    addsd %xmm1, %xmm0

    movsd T_3(%rbp), %xmm1
    mulsd .LC_point3(%rip), %xmm1
    divsd DEN_P(%rbp), %xmm1
    mulsd P_3(%rbp), %xmm1
    addsd %xmm1, %xmm0

    /* q+ = f*sum + (1-f)*q0. */
    movsd .LC_one(%rip), %xmm8
    subsd %xmm10, %xmm8
    mulsd %xmm10, %xmm0
    movsd Q_0(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r11,%r10,1)

    /* Sum omega-_k M_k. */
    movsd T_1(%rbp), %xmm0
    mulsd .LC_point3(%rip), %xmm0
    divsd DEN_M(%rbp), %xmm0
    mulsd M_1(%rbp), %xmm0

    movsd T_2(%rbp), %xmm1
    mulsd .LC_point6(%rip), %xmm1
    divsd DEN_M(%rbp), %xmm1
    mulsd M_2(%rbp), %xmm1
    addsd %xmm1, %xmm0

    movsd T_3(%rbp), %xmm1
    mulsd .LC_point1(%rip), %xmm1
    divsd DEN_M(%rbp), %xmm1
    mulsd M_3(%rbp), %xmm1
    addsd %xmm1, %xmm0

    mulsd %xmm10, %xmm0
    movsd Q_0(%rbp), %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 56(%r11,%r10,1)

    /* Monotonicity limiter. */
    movsd 0(%r11,%r10,1), %xmm0
    movsd 56(%r11,%r10,1), %xmm1
    movsd Q_0(%rbp), %xmm2
    movapd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    movapd %xmm2, %xmm4
    subsd %xmm1, %xmm4
    mulsd %xmm4, %xmm3
    xorpd %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    ja .Lreconstruction_keep

    movsd %xmm2, 0(%r11,%r10,1)
    movsd %xmm2, 56(%r11,%r10,1)

.Lreconstruction_keep:
    addq $8, %r10
    cmpq $56, %r10
    jl .Lvariable_loop

    incq %rcx
    cmpq %r12, %rcx
    jle .Lcell_loop

    /* Face loop, f=0..n. */
    xorl %ecx, %ecx

.Lface_loop:
    movq REC_PTR(%rbp), %rax
    movq %rcx, %rdx
    imulq $112, %rdx, %rdx
    leaq (%rax,%rdx), %rdi      /* Q+ record for cell f-1 */
    leaq 168(%rdi), %rsi        /* Q- record for cell f */

    /* Left state, with density and pressure floors. */
    movsd 0(%rdi), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, L_RHO(%rbp)
    movsd 8(%rdi), %xmm0
    movsd %xmm0, L_U(%rbp)
    movsd 16(%rdi), %xmm0
    movsd %xmm0, L_V(%rbp)
    movsd 24(%rdi), %xmm0
    movsd %xmm0, L_W(%rbp)
    movsd 32(%rdi), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, L_P(%rbp)
    movsd 40(%rdi), %xmm0
    movsd %xmm0, L_GAMMA(%rbp)
    movsd 48(%rdi), %xmm0
    movsd %xmm0, L_EPS(%rbp)

    /* Right state. */
    movsd 0(%rsi), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, R_RHO(%rbp)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, R_U(%rbp)
    movsd 16(%rsi), %xmm0
    movsd %xmm0, R_V(%rbp)
    movsd 24(%rsi), %xmm0
    movsd %xmm0, R_W(%rbp)
    movsd 32(%rsi), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, R_P(%rbp)
    movsd 40(%rsi), %xmm0
    movsd %xmm0, R_GAMMA(%rbp)
    movsd 48(%rsi), %xmm0
    movsd %xmm0, R_EPS(%rbp)

    /*
     * After flooring, all four quantities are positive, so the
     * 0 < x < tiny tests reduce to x < tiny.
     */
    movsd L_RHO(%rbp), %xmm0
    ucomisd %xmm12, %xmm0
    jb .Lzero_riemann
    movsd L_P(%rbp), %xmm0
    ucomisd %xmm12, %xmm0
    jb .Lzero_riemann
    movsd R_RHO(%rbp), %xmm0
    ucomisd %xmm12, %xmm0
    jb .Lzero_riemann
    movsd R_P(%rbp), %xmm0
    ucomisd %xmm12, %xmm0
    jb .Lzero_riemann

    /* Sound speeds. */
    movsd L_GAMMA(%rbp), %xmm0
    mulsd L_P(%rbp), %xmm0
    divsd L_RHO(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, C_L(%rbp)

    movsd R_GAMMA(%rbp), %xmm0
    mulsd R_P(%rbp), %xmm0
    divsd R_RHO(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, C_R(%rbp)

    movsd L_U(%rbp), %xmm0
    subsd C_L(%rbp), %xmm0
    movsd R_U(%rbp), %xmm1
    subsd C_R(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, S_L(%rbp)

    movsd L_U(%rbp), %xmm0
    addsd C_L(%rbp), %xmm0
    movsd R_U(%rbp), %xmm1
    addsd C_R(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, S_R(%rbp)

    /* Total energies per unit volume. */
    movsd L_U(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd L_V(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd L_W(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd L_RHO(%rbp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd L_EPS(%rbp), %xmm0
    movsd %xmm0, E_L(%rbp)

    movsd R_U(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd R_V(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd R_W(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd R_RHO(%rbp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd R_EPS(%rbp), %xmm0
    movsd %xmm0, E_R(%rbp)

    /* Conservative states U_L and U_R. */
    leaq U_L(%rbp), %rdi
    movsd L_RHO(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movapd %xmm0, %xmm1
    mulsd L_U(%rbp), %xmm1
    movsd %xmm1, 8(%rdi)
    movapd %xmm0, %xmm1
    mulsd L_V(%rbp), %xmm1
    movsd %xmm1, 16(%rdi)
    mulsd L_W(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd E_L(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)

    leaq U_R(%rbp), %rdi
    movsd R_RHO(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movapd %xmm0, %xmm1
    mulsd R_U(%rbp), %xmm1
    movsd %xmm1, 8(%rdi)
    movapd %xmm0, %xmm1
    mulsd R_V(%rbp), %xmm1
    movsd %xmm1, 16(%rdi)
    mulsd R_W(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd E_R(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)

    /* Physical fluxes F_L and F_R. */
    leaq F_L(%rbp), %rdi
    movsd L_RHO(%rbp), %xmm0
    mulsd L_U(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movapd %xmm0, %xmm1
    mulsd L_U(%rbp), %xmm1
    addsd L_P(%rbp), %xmm1
    movsd %xmm1, 8(%rdi)
    movapd %xmm0, %xmm1
    mulsd L_V(%rbp), %xmm1
    movsd %xmm1, 16(%rdi)
    mulsd L_W(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd E_L(%rbp), %xmm0
    addsd L_P(%rbp), %xmm0
    mulsd L_U(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)

    leaq F_R(%rbp), %rdi
    movsd R_RHO(%rbp), %xmm0
    mulsd R_U(%rbp), %xmm0
    movsd %xmm0, 0(%rdi)
    movapd %xmm0, %xmm1
    mulsd R_U(%rbp), %xmm1
    addsd R_P(%rbp), %xmm1
    movsd %xmm1, 8(%rdi)
    movapd %xmm0, %xmm1
    mulsd R_V(%rbp), %xmm1
    movsd %xmm1, 16(%rdi)
    mulsd R_W(%rbp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd E_R(%rbp), %xmm0
    addsd R_P(%rbp), %xmm0
    mulsd R_U(%rbp), %xmm0
    movsd %xmm0, 32(%rdi)

    /* Hybrid HLLE selection at marked shocks. */
    testq %rbx, %rbx
    jz .Lhllc_start
    movq (%r14,%rcx,8), %rax
    orq 8(%r14,%rcx,8), %rax
    jnz .Lhlle_start

.Lhllc_start:
    xorpd %xmm1, %xmm1
    movsd S_L(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Lcopy_fl               /* S_L >= 0 */

    /* q* numerator. */
    movsd R_RHO(%rbp), %xmm0
    mulsd R_U(%rbp), %xmm0
    movsd S_R(%rbp), %xmm1
    subsd R_U(%rbp), %xmm1
    mulsd %xmm1, %xmm0

    movsd L_RHO(%rbp), %xmm2
    mulsd L_U(%rbp), %xmm2
    movsd S_L(%rbp), %xmm3
    subsd L_U(%rbp), %xmm3
    mulsd %xmm3, %xmm2

    subsd %xmm2, %xmm0
    addsd L_P(%rbp), %xmm0
    subsd R_P(%rbp), %xmm0

    /* q* denominator. */
    movsd R_RHO(%rbp), %xmm4
    movsd S_R(%rbp), %xmm5
    subsd R_U(%rbp), %xmm5
    mulsd %xmm5, %xmm4

    movsd L_RHO(%rbp), %xmm6
    movsd S_L(%rbp), %xmm7
    subsd L_U(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm4

    divsd %xmm4, %xmm0
    movsd %xmm0, Q_STAR(%rbp)

    /* p* = rho_L (S_L-u_L)(q*-u_L) + p_L. */
    movsd S_L(%rbp), %xmm0
    subsd L_U(%rbp), %xmm0
    mulsd L_RHO(%rbp), %xmm0
    movsd Q_STAR(%rbp), %xmm1
    subsd L_U(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd L_P(%rbp), %xmm0
    movsd %xmm0, P_STAR(%rbp)

    xorpd %xmm1, %xmm1
    movsd Q_STAR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Lleft_star             /* q* >= 0 */

    movsd S_R(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Lright_star            /* q* < 0 and S_R >= 0 */
    jmp .Lcopy_fr

.Lleft_star:
    movsd S_L(%rbp), %xmm0
    subsd L_U(%rbp), %xmm0      /* N_L */
    movsd S_L(%rbp), %xmm1
    subsd Q_STAR(%rbp), %xmm1   /* D_L */

    movsd L_RHO(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, R_STAR(%rbp)

    leaq U_STAR(%rbp), %rdi
    movsd %xmm2, 0(%rdi)
    movapd %xmm2, %xmm3
    mulsd Q_STAR(%rbp), %xmm3
    movsd %xmm3, 8(%rdi)
    movapd %xmm2, %xmm3
    mulsd L_V(%rbp), %xmm3
    movsd %xmm3, 16(%rdi)
    mulsd L_W(%rbp), %xmm2
    movsd %xmm2, 24(%rdi)

    /* (E_L*N_L + p* q* - p_L u_L) / D_L. */
    movsd E_L(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd P_STAR(%rbp), %xmm4
    mulsd Q_STAR(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd L_P(%rbp), %xmm4
    mulsd L_U(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 32(%rdi)

    leaq F_L(%rbp), %rsi
    leaq U_L(%rbp), %rdx
    movsd S_L(%rbp), %xmm7
    jmp .Lstar_flux

.Lright_star:
    movsd S_R(%rbp), %xmm0
    subsd R_U(%rbp), %xmm0      /* N_R */
    movsd S_R(%rbp), %xmm1
    subsd Q_STAR(%rbp), %xmm1   /* D_R */

    movsd R_RHO(%rbp), %xmm2
    mulsd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, R_STAR(%rbp)

    leaq U_STAR(%rbp), %rdi
    movsd %xmm2, 0(%rdi)
    movapd %xmm2, %xmm3
    mulsd Q_STAR(%rbp), %xmm3
    movsd %xmm3, 8(%rdi)
    movapd %xmm2, %xmm3
    mulsd R_V(%rbp), %xmm3
    movsd %xmm3, 16(%rdi)
    mulsd R_W(%rbp), %xmm2
    movsd %xmm2, 24(%rdi)

    /* (E_R*N_R + p* q* - p_R u_R) / D_R. */
    movsd E_R(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd P_STAR(%rbp), %xmm4
    mulsd Q_STAR(%rbp), %xmm4
    addsd %xmm4, %xmm3
    movsd R_P(%rbp), %xmm4
    mulsd R_U(%rbp), %xmm4
    subsd %xmm4, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, 32(%rdi)

    leaq F_R(%rbp), %rsi
    leaq U_R(%rbp), %rdx
    movsd S_R(%rbp), %xmm7

.Lstar_flux:
    /* F = F_s + S_s (U*_s-U_s), component by component. */
    leaq U_STAR(%rbp), %rdi
    leaq (%rcx,%rcx,4), %rax
    leaq (%r15,%rax,8), %r11
    xorl %r10d, %r10d

.Lstar_component_loop:
    movsd (%rdi,%r10,1), %xmm0
    subsd (%rdx,%r10,1), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rsi,%r10,1), %xmm0
    movsd %xmm0, (%r11,%r10,1)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lstar_component_loop
    jmp .Lapply_viscosity

.Lhlle_start:
    xorpd %xmm1, %xmm1
    movsd S_L(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    ja .Lcopy_fl                /* S_L > 0 */

    movsd S_R(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lcopy_fr                /* S_L <= 0 and S_R < 0 */

    /* Save S_R-S_L and S_R*S_L in scratch slots. */
    movsd S_R(%rbp), %xmm0
    subsd S_L(%rbp), %xmm0
    movsd %xmm0, Q_STAR(%rbp)
    movsd S_R(%rbp), %xmm0
    mulsd S_L(%rbp), %xmm0
    movsd %xmm0, P_STAR(%rbp)

    leaq F_L(%rbp), %rdi
    leaq F_R(%rbp), %rsi
    leaq U_L(%rbp), %rdx
    leaq U_R(%rbp), %r8
    leaq (%rcx,%rcx,4), %rax
    leaq (%r15,%rax,8), %r9
    xorl %r10d, %r10d

.Lhlle_component_loop:
    movsd S_R(%rbp), %xmm0
    mulsd (%rdi,%r10,1), %xmm0
    movsd S_L(%rbp), %xmm1
    mulsd (%rsi,%r10,1), %xmm1
    subsd %xmm1, %xmm0

    movsd P_STAR(%rbp), %xmm1
    movsd (%r8,%r10,1), %xmm2
    subsd (%rdx,%r10,1), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd Q_STAR(%rbp), %xmm0
    movsd %xmm0, (%r9,%r10,1)

    addq $8, %r10
    cmpq $40, %r10
    jb .Lhlle_component_loop
    jmp .Lapply_viscosity

.Lzero_riemann:
    leaq (%rcx,%rcx,4), %rax
    leaq (%r15,%rax,8), %rdi
    xorpd %xmm0, %xmm0
    movupd %xmm0, 0(%rdi)
    movupd %xmm0, 16(%rdi)
    movsd %xmm0, 32(%rdi)
    jmp .Lapply_viscosity

.Lcopy_fl:
    leaq F_L(%rbp), %rsi
    jmp .Lcopy_selected

.Lcopy_fr:
    leaq F_R(%rbp), %rsi

.Lcopy_selected:
    leaq (%rcx,%rcx,4), %rax
    leaq (%r15,%rax,8), %rdi
    movupd 0(%rsi), %xmm0
    movupd %xmm0, 0(%rdi)
    movupd 16(%rsi), %xmm0
    movupd %xmm0, 16(%rdi)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 32(%rdi)

.Lapply_viscosity:
    /*
     * rsi = original cell B=f, rdi = original cell A=f-1.
     * nu = cvisc * max(u_A-u_B,0).
     */
    leaq 4(%rcx), %rax
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %rsi
    leaq -56(%rsi), %rdi

    movsd 8(%rdi), %xmm0
    subsd 8(%rsi), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, NU(%rbp)

    leaq (%rcx,%rcx,4), %rax
    leaq (%r15,%rax,8), %r11

    /* Mass component: nu (rho_A-rho_B). */
    movsd 0(%rdi), %xmm0
    subsd 0(%rsi), %xmm0
    mulsd NU(%rbp), %xmm0
    addsd 0(%r11), %xmm0
    movsd %xmm0, 0(%r11)

    /* X-momentum component. */
    movsd 0(%rdi), %xmm0
    mulsd 8(%rdi), %xmm0
    movsd 0(%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NU(%rbp), %xmm0
    addsd 8(%r11), %xmm0
    movsd %xmm0, 8(%r11)

    /* Y-momentum component. */
    movsd 0(%rdi), %xmm0
    mulsd 16(%rdi), %xmm0
    movsd 0(%rsi), %xmm1
    mulsd 16(%rsi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NU(%rbp), %xmm0
    addsd 16(%r11), %xmm0
    movsd %xmm0, 16(%r11)

    /* Z-momentum component. */
    movsd 0(%rdi), %xmm0
    mulsd 24(%rdi), %xmm0
    movsd 0(%rsi), %xmm1
    mulsd 24(%rsi), %xmm1
    subsd %xmm1, %xmm0
    mulsd NU(%rbp), %xmm0
    addsd 24(%r11), %xmm0
    movsd %xmm0, 24(%r11)

    /* Energy of original cell A. */
    movsd 8(%rdi), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rdi), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd 48(%rdi), %xmm0

    /* Energy of original cell B, then the viscous energy flux. */
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    movsd 24(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm2
    mulsd 0(%rsi), %xmm2
    mulsd .LC_half(%rip), %xmm2
    addsd 48(%rsi), %xmm2

    subsd %xmm2, %xmm0
    mulsd NU(%rbp), %xmm0
    addsd 32(%r11), %xmm0
    movsd %xmm0, 32(%r11)

    incq %rcx
    cmpq %r12, %rcx
    jle .Lface_loop

    /* Discard both stack allocations and restore saved registers. */
    leaq -40(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .balign 8
.LC_one:
    .double 1.0
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_point1:
    .double 0.1
.LC_point3:
    .double 0.3
.LC_point6:
    .double 0.6
.LC_half:
    .double 0.5
.LC_quarter:
    .double 0.25
.LC_third:
    .double 0.333333333333333333333333333333333333
.LC_1_6:
    .double 0.166666666666666666666666666666666667
.LC_5_6:
    .double 0.833333333333333333333333333333333333
.LC_7_6:
    .double 1.16666666666666666666666666666666667
.LC_11_6:
    .double 1.83333333333333333333333333333333333
.LC_13_12:
    .double 1.08333333333333333333333333333333333
.LC_three:
    .double 3.0
.LC_four:
    .double 4.0
.LC_weno_eps:
    .double 1e-36

    .section .note.GNU-stack,"",@progbits
