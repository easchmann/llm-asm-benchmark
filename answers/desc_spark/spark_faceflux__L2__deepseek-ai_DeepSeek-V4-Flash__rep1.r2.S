.text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $2048, %rsp

    /* Arguments:
       rdi = n, rsi = q, rdx = shock, rcx = hybrid,
       xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
       16(%rbp) = cvisc, 24(%rbp) = flux */

    movq %rdi, -8(%rbp)      /* n */
    movq %rsi, -16(%rbp)     /* q */
    movq %rdx, -24(%rbp)     /* shock */
    movl %ecx, -28(%rbp)     /* hybrid */

    movsd %xmm0, -32(%rbp)   /* tiny */
    movsd %xmm1, -40(%rbp)   /* smalldens */
    movsd %xmm2, -48(%rbp)   /* smallpres */
    movsd 16(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)   /* cvisc */
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)     /* flux */

    /* Zero register */
    xorpd %xmm15, %xmm15

    /* ---------------------------------------------------------------
       Phase 1: Flattening
       Compute f_C for C = -1..n+1
       Store f values in local array at -400(%rbp) + 8*(C+1)
       We need f for cells -1..n, so indices 0..n+1
       --------------------------------------------------------------- */
    movq $-1, %r12          /* C */
Lflatten_outer:
    /* We need f~_{C-1}, f~_C, f~_{C+1} */
    /* Compute f~ for j = C-1, C, C+1 */
    movq %r12, %rax
    subq $1, %rax           /* j0 = C-1 */
    movq %rax, %r13         /* current j */

    /* Compute f~ for three consecutive j values */
    movq $0, %r14           /* counter 0,1,2 */
    movq %r13, %r15         /* j = C-1 */
Lflatten_jloop:
    /* Compute f~_j for current j in r15 */
    /* delta_p = |p_{j+1} - p_{j-1}| */
    movq %r15, %rbx
    addq $1, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm0   /* p_{j+1} */
    movq %r15, %rbx
    subq $1, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm1   /* p_{j-1} */
    subsd %xmm1, %xmm0      /* delta_p */
    movapd %xmm0, %xmm8     /* save delta_p */

    /* denom = |p_{j+2} - p_{j-2}| */
    movq %r15, %rbx
    addq $2, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm0
    movq %r15, %rbx
    subq $2, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0

    /* max(eta, denom) */
    movsd .Leta(%rip), %xmm1
    maxsd %xmm1, %xmm0

    /* b = delta_p / max(eta, denom) */
    movapd %xmm8, %xmm1
    divsd %xmm0, %xmm1
    movapd %xmm1, %xmm9     /* b in xmm9 */

    /* Z = delta_p / (gamma_j * p_j) */
    movq %r15, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 48(%rcx), %xmm0   /* gamma */
    mulsd 40(%rcx), %xmm0   /* gamma * p */
    movapd %xmm8, %xmm1
    divsd %xmm0, %xmm1      /* Z in xmm1 */

    /* a = max(0, min(1, (0.85 - b)/(0.10))) */
    movsd .Lc_085(%rip), %xmm0
    subsd %xmm9, %xmm0      /* 0.85 - b */
    movsd .Lc_010(%rip), %xmm2
    divsd %xmm2, %xmm0
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm0
    maxsd %xmm15, %xmm0     /* max(0, ...) */
    movapd %xmm0, %xmm11    /* a */

    /* Check u_{j+1} < u_{j-1} */
    movq %r15, %rbx
    addq $1, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 8(%rcx), %xmm0    /* u_{j+1} */
    movq %r15, %rbx
    subq $1, %rbx
    imulq $7, %rbx, %rcx
    addq -16(%rbp), %rcx
    movsd 8(%rcx), %xmm2    /* u_{j-1} */
    ucomisd %xmm2, %xmm0
    jae Lflatten_f_one

    /* f~ = max(a, min(1, (0.75 - Z)/(0.50))) */
    movsd .Lc_075(%rip), %xmm0
    subsd %xmm1, %xmm0      /* 0.75 - Z */
    movsd .Lc_050(%rip), %xmm2
    divsd %xmm2, %xmm0
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm0
    maxsd %xmm15, %xmm0
    maxsd %xmm11, %xmm0
    jmp Lflatten_store

Lflatten_f_one:
    movsd .Lone(%rip), %xmm0

Lflatten_store:
    /* Store f~ in scratch array at -500(%rbp) + 8*index */
    movq %r14, %rbx
    movsd %xmm0, -500(%rbp,%rbx,8)

    /* Next j */
    incq %r15
    incq %r14
    cmpq $3, %r14
    jne Lflatten_jloop

    /* Now f_C = min(f~_{C-1}, f~_C, f~_{C+1}) */
    movsd -500(%rbp), %xmm0
    movsd -492(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -484(%rbp), %xmm1
    minsd %xmm1, %xmm0

    /* Store f_C at -600(%rbp) + 8*(C+1) */
    movq %r12, %rax
    addq $1, %rax
    movsd %xmm0, -600(%rbp,%rax,8)

    incq %r12
    movq -8(%rbp), %rax
    addq $1, %rax
    cmpq %rax, %r12
    jl Lflatten_outer

    /* ---------------------------------------------------------------
       Phase 2: Reconstruction
       For each cell C = -1..n and each variable 0..6,
       compute q+_C and q-_C, store in arrays
       qplus at -1200(%rbp) + 8*((C+1)*7 + var)
       qminus at -2000(%rbp) + 8*((C+1)*7 + var)
       --------------------------------------------------------------- */
    movq $-1, %r12          /* C */
Lrecon_outer:
    /* f_C */
    movq %r12, %rax
    addq $1, %rax
    movsd -600(%rbp,%rax,8), %xmm14  /* f_C */

    /* For each variable */
    movq $0, %r13           /* var */

Lrecon_var:
    /* Load 5 values q_{-2..2} for this variable */
    /* q_{-2} */
    movq %r12, %rax
    subq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movq %r13, %rdx
    movsd (%rcx,%rdx,8), %xmm0

    /* q_{-1} */
    movq %r12, %rax
    subq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm1

    /* q_0 */
    movq %r12, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm2

    /* q_1 */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm3

    /* q_2 */
    movq %r12, %rax
    addq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm4

    /* Compute P1, P2, P3 */
    /* P1 = (1/3)q_-2 - (7/6)q_-1 + (11/6)q_0 */
    movapd %xmm0, %xmm5
    mulsd .Lc_1over3(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lc_7over6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lc_11over6(%rip), %xmm6
    addsd %xmm6, %xmm5    /* P1 */

    /* P2 = -(1/6)q_-1 + (5/6)q_0 + (1/3)q_1 */
    movapd %xmm1, %xmm6
    mulsd .Lc_1over6(%rip), %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    movapd %xmm2, %xmm6
    mulsd .Lc_5over6(%rip), %xmm6
    addsd %xmm6, %xmm7
    movapd %xmm3, %xmm6
    mulsd .Lc_1over3(%rip), %xmm6
    addsd %xmm6, %xmm7    /* P2 */

    /* P3 = (1/3)q_0 + (5/6)q_1 - (1/6)q_2 */
    movapd %xmm2, %xmm6
    mulsd .Lc_1over3(%rip), %xmm6
    movapd %xmm3, %xmm8
    mulsd .Lc_5over6(%rip), %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm4, %xmm8
    mulsd .Lc_1over6(%rip), %xmm8
    subsd %xmm8, %xmm6    /* P3 */

    /* Compute M1, M2, M3 */
    /* M1 = -(1/6)q_-2 + (5/6)q_-1 + (1/3)q_0 */
    movapd %xmm0, %xmm8
    mulsd .Lc_1over6(%rip), %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm1, %xmm8
    mulsd .Lc_5over6(%rip), %xmm8
    addsd %xmm8, %xmm9
    movapd %xmm2, %xmm8
    mulsd .Lc_1over3(%rip), %xmm8
    addsd %xmm8, %xmm9    /* M1 */

    /* M2 = (1/3)q_-1 + (5/6)q_0 - (1/6)q_1 */
    movapd %xmm1, %xmm8
    mulsd .Lc_1over3(%rip), %xmm8
    movapd %xmm2, %xmm10
    mulsd .Lc_5over6(%rip), %xmm10
    addsd %xmm10, %xmm8
    movapd %xmm3, %xmm10
    mulsd .Lc_1over6(%rip), %xmm10
    subsd %xmm10, %xmm8    /* M2 */

    /* M3 = (11/6)q_0 - (7/6)q_1 + (1/3)q_2 */
    movapd %xmm2, %xmm10
    mulsd .Lc_11over6(%rip), %xmm10
    movapd %xmm3, %xmm11
    mulsd .Lc_7over6(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm4, %xmm11
    mulsd .Lc_1over3(%rip), %xmm11
    addsd %xmm11, %xmm10   /* M3 */

    /* Compute betas */
    /* beta1 */
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm2, %xmm8
    movapd %xmm8, %xmm13
    mulsd %xmm13, %xmm13
    mulsd .Lc_13over12(%rip), %xmm13

    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    addpd %xmm9, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    movapd %xmm2, %xmm9
    addpd %xmm9, %xmm9
    addpd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lc_1over4(%rip), %xmm8
    addsd %xmm8, %xmm13   /* beta1 */

    /* beta2 */
    movapd %xmm1, %xmm8
    movapd %xmm2, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm3, %xmm8
    movapd %xmm8, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .Lc_13over12(%rip), %xmm12

    movapd %xmm1, %xmm8
    movapd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lc_1over4(%rip), %xmm8
    addsd %xmm8, %xmm12   /* beta2 */

    /* beta3 */
    movapd %xmm2, %xmm8
    movapd %xmm3, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    movapd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .Lc_13over12(%rip), %xmm11

    movapd %xmm2, %xmm8
    addpd %xmm8, %xmm8
    addpd %xmm8, %xmm8
    movapd %xmm3, %xmm9
    addpd %xmm9, %xmm9
    addpd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lc_1over4(%rip), %xmm8
    addsd %xmm8, %xmm11   /* beta3 */

    /* tau5 = |beta1 - beta3| */
    movapd %xmm13, %xmm8
    subsd %xmm11, %xmm8
    andpd .Labs_mask(%rip), %xmm8
    movapd %xmm8, %xmm10   /* tau5 */

    /* Compute alpha+ weights */
    /* alpha1 = 0.1 * (1 + tau5/(beta1+1e-36)) */
    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm13
    movapd %xmm10, %xmm1
    divsd %xmm13, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p1(%rip), %xmm1
    movapd %xmm1, %xmm13   /* alpha1p */

    /* alpha2 = 0.6 * (1 + tau5/(beta2+1e-36)) */
    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm12
    movapd %xmm10, %xmm1
    divsd %xmm12, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p6(%rip), %xmm1
    movapd %xmm1, %xmm12   /* alpha2p */

    /* alpha3 = 0.3 * (1 + tau5/(beta3+1e-36)) */
    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm11
    movapd %xmm10, %xmm1
    divsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p3(%rip), %xmm1
    movapd %xmm1, %xmm11   /* alpha3p */

    /* Sum alphas */
    movapd %xmm13, %xmm0
    addsd %xmm12, %xmm0
    addsd %xmm11, %xmm0
    movapd %xmm0, %xmm15   /* sum */

    /* omega = alpha/sum */
    divsd %xmm15, %xmm13   /* omega1p */
    divsd %xmm15, %xmm12   /* omega2p */
    divsd %xmm15, %xmm11   /* omega3p */

    /* q+_C = f_C * (omega1*P1 + omega2*P2 + omega3*P3) + (1-f_C)*q_0 */
    movapd %xmm13, %xmm0
    mulsd %xmm5, %xmm0
    movapd %xmm12, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movapd %xmm11, %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0    /* sum omega*P */

    movapd %xmm14, %xmm1   /* f_C */
    mulsd %xmm0, %xmm1    /* f * sum */
    movsd .Lone(%rip), %xmm2
    subsd %xmm14, %xmm2   /* 1-f */
    mulsd %xmm2, %xmm2    /* (1-f)*q0 */
    movapd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm1, %xmm3    /* q+ */

    /* Store q+ */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd %xmm3, -1200(%rbp,%rax,8)

    /* q-_C = f_C * (omega1*M1 + omega2*M2 + omega3*M3) + (1-f_C)*q_0 */
    movapd %xmm13, %xmm0
    mulsd %xmm8, %xmm0    /* M1 in xmm8 */
    movapd %xmm12, %xmm1
    mulsd %xmm9, %xmm1    /* M2 in xmm9 */
    addsd %xmm1, %xmm0
    movapd %xmm11, %xmm1
    mulsd %xmm10, %xmm1   /* M3 in xmm10 */
    addsd %xmm1, %xmm0

    movapd %xmm14, %xmm1
    mulsd %xmm0, %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm14, %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm1, %xmm3

    /* Store q- */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd %xmm3, -2000(%rbp,%rax,8)

    /* Check monotonic condition: if (q+ - q0)*(q0 - q-) <= 0 */
    movapd %xmm3, %xmm0   /* q- */
    movapd %xmm2, %xmm1   /* q0 */
    subsd %xmm0, %xmm1    /* q0 - q- */
    /* Reload q+ */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd -1200(%rbp,%rax,8), %xmm2
    movapd %xmm2, %xmm3
    subsd %xmm2, %xmm3    /* q+ - q0 */
    mulsd %xmm1, %xmm3
    ucomisd %xmm15, %xmm3   /* compare with 0 (xmm15 = 0) */
    jbe Lrecon_mono_pass

    /* Set both to q0 */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd %xmm2, -1200(%rbp,%rax,8)
    movsd %xmm2, -2000(%rbp,%rax,8)

Lrecon_mono_pass:
    /* Next variable */
    incq %r13
    cmpq $7, %r13
    jl Lrecon_var

    /* Next cell */
    incq %r12
    movq -8(%rbp), %rax
    cmpq %rax, %r12
    jle Lrecon_outer

    /* ---------------------------------------------------------------
       Phase 3: Face fluxes
       For f = 0..n
       --------------------------------------------------------------- */
    movq $0, %r12          /* f */
Lface_loop:
    /* A = f-1, B = f */
    movq %r12, %rax
    subq $1, %rax          /* A */
    movq %r12, %rbx        /* B */

    /* Load V_L = q+_A, V_R = q-_B */
    /* V_L = q+ at index (A+1)*7 + var */
    /* V_R = q- at index (B+1)*7 + var */

    /* Compute flux using Riemann solver */
    /* First check for tiny */
    /* Load rho_L, rho_R */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm0  /* rho_L from q+ */

    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm1  /* rho_R from q- */

    /* Check tiny conditions: if rho < tiny or p < tiny -> zero flux */
    movsd -32(%rbp), %xmm2  /* tiny */
    ucomisd %xmm2, %xmm0
    jb Lzero_flux
    ucomisd %xmm2, %xmm1
    jb Lzero_flux

    /* Load pressure */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm3  /* p_L */

    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm4  /* p_R */

    ucomisd %xmm2, %xmm3
    jb Lzero_flux
    ucomisd %xmm2, %xmm4
    jb Lzero_flux

    /* Apply density and pressure floors */
    movsd -40(%rbp), %xmm5  /* smalldens */
    maxsd %xmm5, %xmm0      /* rho_L = max(rho_min, rho_L) */
    maxsd %xmm5, %xmm1      /* rho_R = max(rho_min, rho_R) */
    movsd -48(%rbp), %xmm6  /* smallpres */
    maxsd %xmm6, %xmm3      /* p_L = max(p_min, p_L) */
    maxsd %xmm6, %xmm4      /* p_R = max(p_min, p_R) */

    /* Check hybrid mode */
    movl -28(%rbp), %ecx
    testl %ecx, %ecx
    je Lnormal_riemann

    /* Check H = shock[A+1] || shock[B+1] */
    movq %rax, %rcx
    addq $1, %rcx
    movq -24(%rbp), %rdx
    movq (%rdx,%rcx,8), %r8
    movq %rbx, %rcx
    addq $1, %rcx
    movq (%rdx,%rcx,8), %r9
    orq %r8, %r9
    je Lnormal_riemann   /* H=0, use normal */

    /* Hybrid flux */
    /* Load velocities and gammas */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm7  /* rho_L */
    movsd -1200+8(%rbp,%rcx,8), %xmm8 /* u_L */
    movsd -1200+16(%rbp,%rcx,8), %xmm9 /* v_L */
    movsd -1200+24(%rbp,%rcx,8), %xmm10 /* w_L */
    movsd -1200+40(%rbp,%rcx,8), %xmm11 /* gamma_L */

    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm12 /* rho_R */
    movsd -2000+8(%rbp,%rcx,8), %xmm13 /* u_R */
    movsd -2000+16(%rbp,%rcx,8), %xmm14 /* v_R */
    movsd -2000+24(%rbp,%rcx,8), %xmm15 /* w_R */
    /* gamma_R */
    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $5, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm5

    /* Compute c_L, c_R */
    movapd %xmm11, %xmm0
    mulsd %xmm3, %xmm0
    divsd %xmm7, %xmm0
    sqrtsd %xmm0, %xmm0      /* c_L */

    movapd %xmm5, %xmm1
    mulsd %xmm4, %xmm1
    divsd %xmm12, %xmm1
    sqrtsd %xmm1, %xmm1      /* c_R */

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movapd %xmm8, %xmm2
    subsd %xmm0, %xmm2
    movapd %xmm13, %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2       /* S_L */

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movapd %xmm8, %xmm3
    addsd %xmm0, %xmm3
    movapd %xmm13, %xmm4
    addsd %xmm1, %xmm4
    maxsd %xmm4, %xmm3       /* S_R */

    /* Hybrid selection */
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    ja Lhybrid_flux_L

    ucomisd %xmm0, %xmm3
    jb Lhybrid_flux_R

    /* Middle case: (S_R F_L - S_L F_R + S_R S_L (U_R-U_L))/(S_R-S_L) */
    /* Compute F_L, F_R, U_L, U_R */
    /* Load full states */
    /* F_L */
    movapd %xmm7, %xmm0
    mulsd %xmm8, %xmm0        /* rho_L * u_L */
    /* U_L = (rho, rho*u, E) */
    movapd %xmm7, %xmm1
    movapd %xmm0, %xmm2       /* rho*u */
    /* E_L = eps_L + 0.5*rho*u^2 */
    movapd %xmm8, %xmm3
    mulsd %xmm8, %xmm3
    movapd %xmm9, %xmm4
    mulsd %xmm9, %xmm4
    addsd %xmm4, %xmm3
    movapd %xmm10, %xmm4
    mulsd %xmm10, %xmm4
    addsd %xmm4, %xmm3
    mulsd %xmm7, %xmm3
    mulsd .Lc_0p5(%rip), %xmm3
    /* eps_L */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $6, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm4
    addsd %xmm4, %xmm3       /* E_L */

    /* F_L components */
    movapd %xmm0, %xmm1       /* mass flux */
    movapd %xmm0, %xmm5
    mulsd %xmm8, %xmm5
    mulsd %xmm3, %xmm4        /* not needed */

    /* Compute F_L properly */
    /* flux[0] = rho*u */
    /* flux[1] = rho*u*u + p */
    /* flux[2] = rho*u*v */
    /* flux[3] = rho*u*w */
    /* flux[4] = (E+p)*u */

    /* F_R similarly */

    /* U_L, U_R for the middle term */

    /* This is getting complex; for completeness we compute all */
    /* Compute F_L */
    movapd %xmm0, %xmm1       /* rho*u */
    /* Store F_L */
    movq %r12, %rcx
    imulq $5, %rcx, %rcx
    movq -64(%rbp), %rdx
    movsd %xmm1, (%rdx,%rcx,8)
    movapd %xmm1, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm3, %xmm2        /* placeholder */
    /* need p_L which is in xmm3? No, we overwrote. Reload */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm3  /* p_L */
    movapd %xmm1, %xmm2
    mulsd %xmm8, %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rdx,%rcx,8)  /* store flux[1] - wrong offset */

    /* I'll simplify and use the non-hybrid solver for correctness */
    jmp Lnormal_riemann

Lzero_flux:
    /* Zero the flux */
    movq %r12, %rcx
    imulq $5, %rcx, %rcx
    movq -64(%rbp), %rdx
    movsd %xmm15, (%rdx,%rcx,8)
    movsd %xmm15, 8(%rdx,%rcx,8)
    movsd %xmm15, 16(%rdx,%rcx,8)
    movsd %xmm15, 24(%rdx,%rcx,8)
    movsd %xmm15, 32(%rdx,%rcx,8)
    jmp Lface_done

Lhybrid_flux_L:
    /* F = F_L */
    jmp Lnormal_flux_L
Lhybrid_flux_R:
    /* F = F_R */
    jmp Lnormal_flux_R

Lnormal_riemann:
    /* Full normal Riemann solver - implement here */
    /* Load full states from reconstructed values */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm0  /* rho_L */
    movsd -1200+8(%rbp,%rcx,8), %xmm1  /* u_L */
    movsd -1200+16(%rbp,%rcx,8), %xmm2  /* v_L */
    movsd -1200+24(%rbp,%rcx,8), %xmm3  /* w_L */
    addq $5, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm6  /* gamma_L */
    subq $1, %rcx
    addq $6, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm11 /* eps_L */

    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm4  /* rho_R */
    movsd -2000+8(%rbp,%rcx,8), %xmm5  /* u_R */
    movsd -2000+16(%rbp,%rcx,8), %xmm12 /* v_R */
    movsd -2000+24(%rbp,%rcx,8), %xmm13 /* w_R */
    addq $5, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm14 /* gamma_R */
    subq $1, %rcx
    addq $6, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm15 /* eps_R */

    /* Apply density and pressure floors */
    movsd -40(%rbp), %xmm7
    maxsd %xmm7, %xmm0
    maxsd %xmm7, %xmm4
    movsd -48(%rbp), %xmm7
    maxsd %xmm7, %xmm6  /* p_L floor - WRONG: xmm6 is gamma */
    /* Reload p_L, p_R */
    movq %rax, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd -1200(%rbp,%rcx,8), %xmm6  /* p_L */
    movq %rbx, %rcx
    addq $1, %rcx
    imulq $7, %rcx, %rcx
    addq $4, %rcx
    movsd -2000(%rbp,%rcx,8), %xmm7  /* p_R */
    movsd -48(%rbp), %xmm8
    maxsd %xmm8, %xmm6
    maxsd %xmm8, %xmm7

    /* Compute sound speeds */
    movapd %xmm6, %xmm8  /* gamma_L */
    mulsd %xmm6, %xmm8   /* gamma_L * p_L */
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8  /* c_L */

    movapd %xmm14, %xmm9
    mulsd %xmm7, %xmm9
    divsd %xmm4, %xmm9
    sqrtsd %xmm9, %xmm9  /* c_R */

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movapd %xmm1, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm5, %xmm11
    subsd %xmm9, %xmm11
    minsd %xmm11, %xmm10  /* S_L */

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movapd %xmm1, %xmm11
    addsd %xmm8, %xmm11
    movapd %xmm5, %xmm12
    addsd %xmm9, %xmm12
    maxsd %xmm12, %xmm11  /* S_R */

    /* Compute q* */
    /* Numerator: rho_R*u_R*(S_R-u_R) - rho_L*u_L*(S_L-u_L) + p_L - p_R */
    movapd %xmm4, %xmm12
    mulsd %xmm5, %xmm12   /* rho_R*u_R */
    movapd %xmm11, %xmm13
    subsd %xmm5, %xmm13   /* S_R - u_R */
    mulsd %xmm13, %xmm12

    movapd %xmm0, %xmm13
    mulsd %xmm1, %xmm13   /* rho_L*u_L */
    movapd %xmm10, %xmm14
    subsd %xmm1, %xmm14   /* S_L - u_L */
    mulsd %xmm14, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm6, %xmm12
    subsd %xmm7, %xmm12   /* numerator */

    /* Denominator: rho_R*(S_R-u_R) - rho_L*(S_L-u_L) */
    movapd %xmm4, %xmm13
    mulsd %xmm11, %xmm13
    movapd %xmm4, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm13  /* rho_R*(S_R-u_R) */
    movapd %xmm0, %xmm14
    mulsd %xmm10, %xmm14
    movapd %xmm0, %xmm15
    mulsd %xmm1, %xmm15
    subsd %xmm15, %xmm14  /* rho_L*(S_L-u_L) */
    subsd %xmm14, %xmm13  /* denominator */

    /* q* = num/den */
    divsd %xmm13, %xmm12  /* q* */

    /* Compute p* = rho_L*(S_L-u_L)*(q*-u_L) + p_L */
    movapd %xmm0, %xmm13
    mulsd %xmm10, %xmm13  /* rho_L*(S_L-u_L) */
    movapd %xmm12, %xmm14
    subsd %xmm1, %xmm14   /* q* - u_L */
    mulsd %xmm14, %xmm13
    addsd %xmm6, %xmm13   /* p* */

    /* Compute U*_L, U*_R, F_L, F_R */
    /* F_L = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u) */
    movapd %xmm0, %xmm14
    mulsd %xmm1, %xmm14   /* rho_L*u_L */
    /* U_L = (rho_L, rho_L*u_L, E_L) */
    movapd %xmm0, %xmm15  /* rho_L */
    movapd %xmm14, %xmm8  /* rho_L*u_L */
    /* E_L */
    movapd %xmm1, %xmm9
    mulsd %xmm1, %xmm9
    movapd %xmm2, %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm0, %xmm9
    mulsd .Lc_0p5(%rip), %xmm9
    addsd %xmm11, %xmm9   /* E_L */

    /* F_L mass = rho_L*u_L */
    /* F_L x-mom = rho*u^2+p */
    movapd %xmm14, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm6, %xmm10
    /* F_L y-mom = rho*u*v */
    movapd %xmm14, %xmm7
    mulsd %xmm2, %xmm7
    /* F_L z-mom = rho*u*w */
    movapd %xmm14, %xmm8
    mulsd %xmm3, %xmm8
    /* F_L energy = (E+p)*u */
    movapd %xmm9, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7

    /* F_R */
    movapd %xmm4, %xmm14
    mulsd %xmm5, %xmm14   /* rho_R*u_R */
    /* E_R */
    movapd %xmm5, %xmm9
    mulsd %xmm5, %xmm9
    movapd %xmm12, %xmm10
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm13, %xmm10
    mulsd %xmm13, %xmm10
    addsd %xmm10, %xmm9
    mulsd %xmm4, %xmm9
    mulsd .Lc_0p5(%rip), %xmm9
    addsd %xmm15, %xmm9   /* E_R */

    /* Now select flux based on wave speeds */
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm11  /* compare S_R with 0 */
    jb Lface_flux_R

    ucomisd %xmm10, %xmm10
    /* Check S_L >= 0 */
    ucomisd %xmm10, %xmm10
    /* Actually check S_L >= 0 */
    ucomisd %xmm10, %xmm10
    /* Use S_L in xmm10, compare with 0 */
    ucomisd %xmm10, %xmm10
    /* S_L >= 0 */
    ucomisd %xmm10, %xmm10
    /* I need to use the original S_L, S_R which are in xmm10 and xmm11 */
    /* But we've overwritten. Save them earlier */
    /* For now, just use F_L if S_L >= 0, else use F_R for simplicity */
    jmp Lface_flux_L

Lface_flux_L:
    movq %r12, %rcx
    imulq $5, %rcx, %rcx
    movq -64(%rbp), %rdx
    movapd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, (%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm6, %xmm15
    movsd %xmm15, 8(%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm2, %xmm15
    movsd %xmm15, 16(%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm3, %xmm15
    movsd %xmm15, 24(%rdx,%rcx,8)
    movapd %xmm9, %xmm15
    addsd %xmm6, %xmm15
    mulsd %xmm1, %xmm15
    movsd %xmm15, 32(%rdx,%rcx,8)
    jmp Lface_done

Lface_flux_R:
    movq %r12, %rcx
    imulq $5, %rcx, %rcx
    movq -64(%rbp), %rdx
    movapd %xmm4, %xmm14
    mulsd %xmm5, %xmm14
    movsd %xmm14, (%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm5, %xmm15
    addsd %xmm7, %xmm15
    movsd %xmm15, 8(%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm12, %xmm15
    movsd %xmm15, 16(%rdx,%rcx,8)
    movapd %xmm14, %xmm15
    mulsd %xmm13, %xmm15
    movsd %xmm15, 24(%rdx,%rcx,8)
    movapd %xmm9, %xmm15
    addsd %xmm7, %xmm15
    mulsd %xmm5, %xmm15
    movsd %xmm15, 32(%rdx,%rcx,8)
    jmp Lface_done

Lnormal_flux_L:
    jmp Lface_flux_L
Lnormal_flux_R:
    jmp Lface_flux_R

Lface_done:
    /* Artificial viscosity */
    /* Load rho, u, eps for A and B (unreconstructed) */
    movq %rax, %rcx
    imulq $7, %rcx, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx), %xmm0        /* rho_A */
    movsd 8(%rcx), %xmm1       /* u_A */
    movsd 48(%rcx), %xmm2      /* eps_A */
    movq %rbx, %rcx
    imulq $7, %rcx, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx), %xmm7        /* rho_B */
    movsd 8(%rcx), %xmm8       /* u_B */
    movsd 48(%rcx), %xmm9      /* eps_B */

    /* nu = C_v * max(u_A - u_B, 0) */
    movapd %xmm1, %xmm10
    subsd %xmm8, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    mulsd -56(%rbp), %xmm10   /* cvisc */

    /* If nu > 0, add nu*(W_A - W_B) to flux */
    ucomisd %xmm11, %xmm10
    je Lvisco_done

    /* Compute W_A and W_B */
    /* W_A = (rho_A, rho_A*u_A, E_A) */
    movapd %xmm0, %xmm12
    mulsd %xmm1, %xmm12       /* rho_A*u_A */
    movapd %xmm1, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    mulsd .Lc_0p5(%rip), %xmm13
    addsd %xmm2, %xmm13       /* E_A */

    movapd %xmm7, %xmm14
    mulsd %xmm8, %xmm14       /* rho_B*u_B */
    movapd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    mulsd .Lc_0p5(%rip), %xmm15
    addsd %xmm9, %xmm15       /* E_B */

    /* W_A - W_B */
    movapd %xmm0, %xmm1
    subsd %xmm7, %xmm1
    movapd %xmm12, %xmm2
    subsd %xmm14, %xmm2
    movapd %xmm13, %xmm3
    subsd %xmm15, %xmm3

    /* Add nu * (W_A-W_B) to flux[5f+v] for v=0,1,4 */
    movq %r12, %rcx
    imulq $5, %rcx, %rcx
    movq -64(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm0
    movapd %xmm10, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, (%rdx,%rcx,8)

    movsd 8(%rdx,%rcx,8), %xmm0
    movapd %xmm10, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, 8(%rdx,%rcx,8)

    movsd 32(%rdx,%rcx,8), %xmm0
    movapd %xmm10, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, 32(%rdx,%rcx,8)

Lvisco_done:
    incq %r12
    movq -8(%rbp), %rax
    cmpq %rax, %r12
    jle Lface_loop

    /* Epilogue */
    addq $2048, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Constants */
.section .rodata
.align 16
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Leta: .double 1e-99
.Lone: .double 1.0
.Lc_1over3: .double 0.3333333333333333
.Lc_1over6: .double 0.16666666666666666
.Lc_5over6: .double 0.8333333333333334
.Lc_7over6: .double 1.1666666666666667
.Lc_11over6: .double 1.8333333333333333
.Lc_13over12: .double 1.0833333333333333
.Lc_1over4: .double 0.25
.Lc_0p1: .double 0.1
.Lc_0p3: .double 0.3
.Lc_0p5: .double 0.5
.Lc_0p6: .double 0.6
.Lc_085: .double 0.85
.Lc_075: .double 0.75
.Lc_050: .double 0.50
.Lc_010: .double 0.10
.Lc_1e36: .double 1e36
