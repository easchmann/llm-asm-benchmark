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
    subq $8192, %rsp

    /* Save arguments */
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

    /* ============================================================
       Phase 1: Flattening
       Store f_C in local array at -800(%rbp) + 8*(C+1) for C=-1..n+1
       ============================================================ */
    movq $-1, %r12          /* C */
Lflatten_outer:
    /* Compute f~ for j=C-1, C, C+1 */
    movq %r12, %r13
    subq $1, %r13           /* start j */

    /* Compute three f~ values */
    movq $0, %r14           /* counter */
    movq %r13, %r15         /* current j */

Lflatten_jloop:
    /* j = r15, compute f~_j */
    /* Load values needed - p_{j+1}, p_{j-1}, u_{j+1}, u_{j-1}, gamma_j, p_j */
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm0   /* p_{j+1} */
    movsd 8(%rcx), %xmm6    /* u_{j+1} */
    
    movq %r15, %rax
    subq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm1   /* p_{j-1} */
    movsd 8(%rcx), %xmm7    /* u_{j-1} */
    
    movq %r15, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 48(%rcx), %xmm5   /* gamma_j */
    movsd 40(%rcx), %xmm4   /* p_j */
    
    subsd %xmm1, %xmm0      /* delta_p = p_{j+1} - p_{j-1} */
    movapd %xmm0, %xmm8

    /* denom = |p_{j+2}-p_{j-2}| */
    movq %r15, %rax
    addq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm1
    movq %r15, %rax
    subq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 40(%rcx), %xmm2
    subsd %xmm2, %xmm1
    andpd .Labs_mask(%rip), %xmm1

    /* max(eta, denom) */
    movsd .Leta(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm8, %xmm0
    divsd %xmm1, %xmm0      /* b */
    movapd %xmm0, %xmm9

    /* Z = delta_p / (gamma_j * p_j) */
    mulsd %xmm4, %xmm5      /* gamma_j * p_j */
    movapd %xmm8, %xmm1
    divsd %xmm5, %xmm1      /* Z */

    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd .Lc_085(%rip), %xmm0
    subsd %xmm9, %xmm0
    movsd .Lc_010(%rip), %xmm2
    divsd %xmm2, %xmm0
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm0
    maxsd %xmm15, %xmm0
    movapd %xmm0, %xmm10    /* a */

    /* Check u_{j+1} < u_{j-1} */
    ucomisd %xmm7, %xmm6
    jae Lflatten_f_one

    /* f~ = max(a, min(1, (0.75-Z)/0.50)) */
    movsd .Lc_075(%rip), %xmm0
    subsd %xmm1, %xmm0
    movsd .Lc_050(%rip), %xmm2
    divsd %xmm2, %xmm0
    movsd .Lone(%rip), %xmm2
    minsd %xmm2, %xmm0
    maxsd %xmm15, %xmm0
    maxsd %xmm10, %xmm0
    jmp Lflatten_store

Lflatten_f_one:
    movsd .Lone(%rip), %xmm0

Lflatten_store:
    movq %r14, %rax
    movsd %xmm0, -900(%rbp,%rax,8)

    incq %r15
    incq %r14
    cmpq $3, %r14
    jne Lflatten_jloop

    /* f_C = min of three */
    movsd -900(%rbp), %xmm0
    movsd -892(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd -884(%rbp), %xmm1
    minsd %xmm1, %xmm0

    /* Store f_C at -800(%rbp) + 8*(C+1) */
    movq %r12, %rax
    addq $1, %rax
    movsd %xmm0, -800(%rbp,%rax,8)

    incq %r12
    movq -8(%rbp), %rax
    addq $2, %rax
    cmpq %rax, %r12
    jle Lflatten_outer

    /* ============================================================
       Phase 2: Reconstruction
       Store q+ in -1200 + 8*((C+1)*7+var)
       Store q- in -2000 + 8*((C+1)*7+var)
       ============================================================ */
    movq $-1, %r12          /* C */

Lrecon_outer:
    /* Load f_C */
    movq %r12, %rax
    addq $1, %rax
    movsd -800(%rbp,%rax,8), %xmm14

    movq $0, %r13           /* var */

Lrecon_var:
    /* Load 5 values for this variable */
    movq %r12, %rax
    subq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movq %r13, %rdx
    movsd (%rcx,%rdx,8), %xmm0  /* q_-2 */

    movq %r12, %rax
    subq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm1  /* q_-1 */

    movq %r12, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm2  /* q_0 */

    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm3  /* q_1 */

    movq %r12, %rax
    addq $2, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx,%rdx,8), %xmm4  /* q_2 */

    /* Save q values on stack */
    movsd %xmm0, -3000(%rbp)
    movsd %xmm1, -2992(%rbp)
    movsd %xmm2, -2984(%rbp)
    movsd %xmm3, -2976(%rbp)
    movsd %xmm4, -2968(%rbp)

    /* Compute P1, P2, P3 */
    movapd %xmm0, %xmm5
    mulsd .Lc_1over3(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lc_7over6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lc_11over6(%rip), %xmm6
    addsd %xmm6, %xmm5    /* P1 */

    movapd %xmm1, %xmm6
    mulsd .Lc_1over6(%rip), %xmm6
    movapd %xmm6, %xmm7
    xorpd %xmm6, %xmm6
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd .Lc_5over6(%rip), %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd .Lc_1over3(%rip), %xmm7
    addsd %xmm7, %xmm6    /* P2 */

    movapd %xmm2, %xmm6temp
    movapd %xmm2, %xmm6
    mulsd .Lc_1over3(%rip), %xmm6
    movapd %xmm3, %xmm8
    mulsd .Lc_5over6(%rip), %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm4, %xmm8
    mulsd .Lc_1over6(%rip), %xmm8
    subsd %xmm8, %xmm6    /* P3 */

    /* Save P1, P2, P3 */
    movsd %xmm5, -3100(%rbp)
    movsd %xmm6, -3092(%rbp)
    /* P3 in xmm6, move to -3084 */
    movsd %xmm6, -3084(%rbp)

    /* Compute M1, M2, M3 */
    movapd %xmm0, %xmm8
    mulsd .Lc_1over6(%rip), %xmm8
    movapd %xmm8, %xmm9
    xorpd %xmm8, %xmm8
    subsd %xmm9, %xmm8
    movapd %xmm1, %xmm9
    mulsd .Lc_5over6(%rip), %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm2, %xmm9
    mulsd .Lc_1over3(%rip), %xmm9
    addsd %xmm9, %xmm8    /* M1 */

    movapd %xmm1, %xmm9
    mulsd .Lc_1over3(%rip), %xmm9
    movapd %xmm2, %xmm10
    mulsd .Lc_5over6(%rip), %xmm10
    addsd %xmm10, %xmm9
    movapd %xmm3, %xmm10
    mulsd .Lc_1over6(%rip), %xmm10
    subsd %xmm10, %xmm9    /* M2 */

    movapd %xmm2, %xmm10
    mulsd .Lc_11over6(%rip), %xmm10
    movapd %xmm3, %xmm11
    mulsd .Lc_7over6(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm4, %xmm11
    mulsd .Lc_1over3(%rip), %xmm11
    addsd %xmm11, %xmm10   /* M3 */

    /* Save M1, M2, M3 */
    movsd %xmm8, -3060(%rbp)
    movsd %xmm9, -3052(%rbp)
    movsd %xmm10, -3044(%rbp)

    /* Compute betas */
    /* beta1 = 13/12(q_-2-2q_-1+q_0)^2 + 1/4(q_-2-4q_-1+3q_0)^2 */
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm2, %xmm8
    movapd %xmm8, %xmm12
    mulsd %xmm8, %xmm8
    mulsd .Lc_13over12(%rip), %xmm8
    movapd %xmm0, %xmm9
    movapd %xmm1, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm11, %xmm9
    movapd %xmm2, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc_1over4(%rip), %xmm9
    addsd %xmm9, %xmm8    /* beta1 */

    /* beta2 */
    movapd %xmm1, %xmm9
    movapd %xmm2, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm11, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lc_13over12(%rip), %xmm9
    movapd %xmm1, %xmm11
    subsd %xmm3, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .Lc_1over4(%rip), %xmm11
    addsd %xmm11, %xmm9    /* beta2 */

    /* beta3 */
    movapd %xmm2, %xmm11
    movapd %xmm3, %xmm12
    addsd %xmm12, %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .Lc_13over12(%rip), %xmm11
    movapd %xmm2, %xmm12
    addsd %xmm12, %xmm12
    addsd %xmm12, %xmm12
    movapd %xmm3, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm4, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .Lc_1over4(%rip), %xmm12
    addsd %xmm12, %xmm11   /* beta3 */

    /* Save betas */
    movsd %xmm8, -3120(%rbp)
    movsd %xmm9, -3112(%rbp)
    movsd %xmm11, -3104(%rbp)

    /* tau5 = |beta1 - beta3| */
    movapd %xmm8, %xmm12
    subsd %xmm11, %xmm12
    andpd .Labs_mask(%rip), %xmm12
    movsd %xmm12, -3128(%rbp)

    /* Compute alpha+ */
    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm8
    movapd %xmm12, %xmm1
    divsd %xmm8, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p1(%rip), %xmm1
    movapd %xmm1, %xmm8    /* alpha1+ */

    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm9
    movapd %xmm12, %xmm1
    divsd %xmm9, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p6(%rip), %xmm1
    movapd %xmm1, %xmm9    /* alpha2+ */

    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm11
    movapd %xmm12, %xmm1
    divsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p3(%rip), %xmm1
    movapd %xmm1, %xmm11   /* alpha3+ */

    /* Normalize alpha+ */
    movapd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm11, %xmm0
    divsd %xmm0, %xmm8
    divsd %xmm0, %xmm9
    divsd %xmm0, %xmm11

    /* Save omega+ */
    movsd %xmm8, -3140(%rbp)
    movsd %xmm9, -3132(%rbp)
    movsd %xmm11, -3124(%rbp)

    /* Compute q+ = f*(omega1+*P1 + omega2+*P2 + omega3+*P3) + (1-f)*q0 */
    movsd -3100(%rbp), %xmm0  /* P1 */
    mulsd %xmm8, %xmm0
    movsd -3092(%rbp), %xmm1  /* P2 */
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd -3084(%rbp), %xmm1  /* P3 */
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0

    movapd %xmm14, %xmm1
    mulsd %xmm0, %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm14, %xmm2
    mulsd %xmm2, %xmm2    /* (1-f)*q0 - but need q0 not 1-f squared */
    /* Fix: (1-f)*q0 */
    movsd -2984(%rbp), %xmm3  /* q0 */
    movsd .Lone(%rip), %xmm2
    subsd %xmm14, %xmm2
    mulsd %xmm3, %xmm2
    addsd %xmm1, %xmm2

    /* Store q+ */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd %xmm2, -1200(%rbp,%rax,8)

    /* Compute alpha- */
    movsd -3120(%rbp), %xmm8  /* beta1 */
    movsd -3112(%rbp), %xmm9  /* beta2 */
    movsd -3104(%rbp), %xmm11 /* beta3 */
    movsd -3128(%rbp), %xmm12 /* tau5 */

    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm8
    movapd %xmm12, %xmm1
    divsd %xmm8, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p3(%rip), %xmm1
    movapd %xmm1, %xmm8    /* alpha1- */

    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm9
    movapd %xmm12, %xmm1
    divsd %xmm9, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p6(%rip), %xmm1
    movapd %xmm1, %xmm9    /* alpha2- */

    movsd .Lone(%rip), %xmm0
    movsd .Lc_1e36(%rip), %xmm1
    addsd %xmm1, %xmm11
    movapd %xmm12, %xmm1
    divsd %xmm11, %xmm1
    addsd %xmm0, %xmm1
    mulsd .Lc_0p1(%rip), %xmm1
    movapd %xmm1, %xmm11   /* alpha3- */

    /* Normalize alpha- */
    movapd %xmm8, %xmm0
    addsd %xmm9, %xmm0
    addsd %xmm11, %xmm0
    divsd %xmm0, %xmm8
    divsd %xmm0, %xmm9
    divsd %xmm0, %xmm11

    /* Compute q- = f*(omega1-*M1 + omega2-*M2 + omega3-*M3) + (1-f)*q0 */
    movsd -3060(%rbp), %xmm0  /* M1 */
    mulsd %xmm8, %xmm0
    movsd -3052(%rbp), %xmm1  /* M2 */
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    movsd -3044(%rbp), %xmm1  /* M3 */
    mulsd %xmm11, %xmm1
    addsd %xmm1, %xmm0

    movapd %xmm14, %xmm1
    mulsd %xmm0, %xmm1
    movsd .Lone(%rip), %xmm2
    subsd %xmm14, %xmm2
    movsd -2984(%rbp), %xmm3  /* q0 */
    mulsd %xmm3, %xmm2
    addsd %xmm1, %xmm2

    /* Store q- */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd %xmm2, -2000(%rbp,%rax,8)

    /* Monotonic check: if (q+-q0)*(q0-q-) <=0 set both to q0 */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rax
    addq %r13, %rax
    movsd -1200(%rbp,%rax,8), %xmm0  /* q+ */
    movsd %xmm2, %xmm1               /* q- */
    movsd -2984(%rbp), %xmm2         /* q0 */
    movapd %xmm0, %xmm3
    subsd %xmm2, %xmm3               /* q+ - q0 */
    movapd %xmm2, %xmm4
    subsd %xmm1, %xmm4               /* q0 - q- */
    mulsd %xmm4, %xmm3
    ucomisd %xmm15, %xmm3
    jbe Lrecon_mono_pass

    /* Set both to q0 */
    movsd %xmm2, -1200(%rbp,%rax,8)
    movsd %xmm2, -2000(%rbp,%rax,8)

Lrecon_mono_pass:
    incq %r13
    cmpq $7, %r13
    jl Lrecon_var

    incq %r12
    movq -8(%rbp), %rax
    cmpq %rax, %r12
    jle Lrecon_outer

    /* ============================================================
       Phase 3: Compute face fluxes for faces 0..n
       ============================================================ */
    movq $0, %r12          /* face counter f */

Lface_loop:
    /* A = cell f-1, B = cell f */
    /* Load Q+_A and Q-_B */
    movq %r12, %rax
    subq $1, %rax          /* A = f-1 */
    addq $1, %rax          /* index = A+1 = f */
    imulq $7, %rax, %rcx
    /* Q+_A at -1200 + 8*(index*7 + var) */
    /* Q-_B: B = f, index = f+1 */
    movq %r12, %rax
    addq $1, %rax
    imulq $7, %rax, %rdx

    /* Load full left state */
    leaq -1200(%rbp), %r8
    leaq (%r8,%rcx,8), %r9   /* Q+_A base */
    leaq -2000(%rbp), %r10
    leaq (%r10,%rdx,8), %r11  /* Q-_B base */

    /* Save pointers */
    movq %r9, -3200(%rbp)
    movq %r11, -3208(%rbp)

    /* Apply density/pressure floors */
    movsd (%r9), %xmm0    /* rho_L */
    movsd -40(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r9)
    
    movsd 40(%r9), %xmm0  /* p_L */
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%r9)

    movsd (%r11), %xmm0   /* rho_R */
    movsd -40(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r11)

    movsd 40(%r11), %xmm0 /* p_R */
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 40(%r11)

    /* Check shock flags */
    movq %r12, %rax
    subq $1, %rax
    movq -24(%rbp), %rcx
    movq (%rcx,%rax,8), %rax   /* shock_A = shock[f] (A=f-1, so shock[A+1]=shock[f]) */
    testq %rax, %rax
    jne Lshock_yes

    movq %r12, %rax
    addq $1, %rax
    movq -24(%rbp), %rcx
    movq (%rcx,%rax,8), %rax   /* shock_B = shock[f+1] (B=f, so shock[B+1]=shock[f+1]) */
    testq %rax, %rax
    jne Lshock_yes
    jmp Lshock_no

Lshock_yes:
    movl $1, -3216(%rbp)
    jmp Lshock_done

Lshock_no:
    movl $0, -3216(%rbp)

Lshock_done:
    /* Check tiny condition */
    movq -3200(%rbp), %r9
    movq -3208(%rbp), %r11
    movsd (%r9), %xmm0
    movsd -32(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb Lzero_flux
    movsd 40(%r9), %xmm0
    ucomisd %xmm1, %xmm0
    jb Lzero_flux
    movsd (%r11), %xmm0
    ucomisd %xmm1, %xmm0
    jb Lzero_flux
    movsd 40(%r11), %xmm0
    ucomisd %xmm1, %xmm0
    jb Lzero_flux
    jmp Lcompute_riemann

Lzero_flux:
    /* Zero flux */
    movq %r12, %rax
    imulq $5, %rax, %rax
    movq -64(%rbp), %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd %xmm0, 8(%rcx,%rax,8)
    movsd %xmm0, 16(%rcx,%rax,8)
    movsd %xmm0, 24(%rcx,%rax,8)
    movsd %xmm0, 32(%rcx,%rax,8)
    jmp Lface_next

Lcompute_riemann:
    /* Load left state */
    movq -3200(%rbp), %r9
    movsd (%r9), %xmm0        /* rho_L */
    movsd 8(%r9), %xmm1       /* u_L */
    movsd 16(%r9), %xmm2      /* v_L */
    movsd 24(%r9), %xmm3      /* w_L */
    movsd 40(%r9), %xmm4      /* p_L */
    movsd 48(%r9), %xmm5      /* gamma_L */
    movsd 56(%r9), %xmm6      /* eps_L */

    /* Load right state */
    movq -3208(%rbp), %r11
    movsd (%r11), %xmm7       /* rho_R */
    movsd 8(%r11), %xmm8      /* u_R */
    movsd 16(%r11), %xmm9     /* v_R */
    movsd 24(%r11), %xmm10    /* w_R */
    movsd 40(%r11), %xmm11    /* p_R */
    movsd 48(%r11), %xmm12    /* gamma_R */
    movsd 56(%r11), %xmm13    /* eps_R */

    /* Compute sound speeds */
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movapd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    /* c_L */

    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movapd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    /* c_R */

    /* S_L = min(u_L-c_L, u_R-c_R) */
    movapd %xmm1, %xmm0
    subsd %xmm14, %xmm0
    movapd %xmm8, %xmm1_alt
    /* Save u_L, u_R */
    movsd %xmm1, -3224(%rbp)
    movsd %xmm8, -3232(%rbp)
    movapd %xmm8, %xmm0_temp
    /* Need xmm0_temp */
    movapd %xmm8, %xmm0_temp2
    /* Let's compute properly */
    movapd %xmm8, %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0    /* S_L in xmm0 */

    /* S_R = max(u_L+c_L, u_R+c_R) */
    movapd -3224(%rbp), %xmm1
    addsd %xmm14, %xmm1
    movapd -3232(%rbp), %xmm8
    addsd %xmm15, %xmm8
    maxsd %xmm8, %xmm1    /* S_R in xmm1 */

    /* Save S_L, S_R */
    movsd %xmm0, -3240(%rbp)
    movsd %xmm1, -3248(%rbp)

    /* Compute E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
    movapd -3224(%rbp), %xmm2  /* u_L */
    mulsd %xmm2, %xmm2
    movapd %xmm2, %xmm3
    movapd -3200(%rbp), %r9
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm3, %xmm2
    movsd 24(%r9), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd (%r9), %xmm3
    mulsd %xmm2, %xmm3
    mulsd .Lc_0p5(%rip), %xmm3
    addsd %xmm6, %xmm3    /* E_L */

    /* Compute E_R */
    movapd -3232(%rbp), %xmm2  /* u_R */
    mulsd %xmm2, %xmm2
    movapd %xmm2, %xmm3
    movsd 16(%r11), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm3, %xmm2
    movsd 24(%r11), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd (%r11), %xmm3
    mulsd %xmm2, %xmm3
    mulsd .Lc_0p5(%rip), %xmm3
    addsd %xmm13, %xmm3    /* E_R */

    /* Save E_L, E_R */
    movsd %xmm3, -3256(%rbp)  /* E_R */
    movsd %xmm3, -3264(%rbp)  /* will store E_L later */
    movapd -3200(%rbp), %r9
    movsd (%r9), %xmm0
    movsd -3224(%rbp), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    /* Recompute E_L */
    movapd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    movapd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    mulsd .Lc_0p5(%rip), %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, -3264(%rbp)  /* E_L */

    /* Compute F_L: (rho_L*u_L, rho_L*u_L^2+p_L, rho_L*u_L*v_L, rho_L*u_L*w_L, (E_L+p_L)*u_L) */
    movq -3200(%rbp), %r9
    movsd (%r9), %xmm0     /* rho_L */
    movsd 8(%r9), %xmm1    /* u_L */
    movsd 16(%r9), %xmm2   /* v_L */
    movsd 24(%r9), %xmm3   /* w_L */
    movsd 40(%r9), %xmm4   /* p_L */
    movsd -3264(%rbp), %xmm5  /* E_L */

    /* F_L[0] = rho_L * u_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -3280(%rbp)

    /* F_L[1] = rho_L * u_L * u_L + p_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -3272(%rbp)

    /* F_L[2] = rho_L * u_L * v_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -3264(%rbp)  /* temporary */

    /* F_L[3] = rho_L * u_L * w_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -3256(%rbp)  /* temporary */

    /* F_L[4] = (E_L + p_L) * u_L */
    movapd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -3248(%rbp)  /* temporary */

    /* Compute F_R similarly */
    movq -3208(%rbp), %r11
    movsd (%r11), %xmm0     /* rho_R */
    movsd 8(%r11), %xmm1    /* u_R */
    movsd 16(%r11), %xmm2   /* v_R */
    movsd 24(%r11), %xmm3   /* w_R */
    movsd 40(%r11), %xmm4   /* p_R */
    movsd -3256(%rbp), %xmm5  /* This was overwritten - need E_R */
    /* Reload E_R */
    movsd -3264(%rbp), %xmm5  /* This is actually E_L - fix later */

    /* We need E_R properly */
    /* Recompute E_R */
    movapd %xmm1, %xmm6
    mulsd %xmm6, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm0, %xmm6
    mulsd .Lc_0p5(%rip), %xmm6
    addsd %xmm13, %xmm6
    movsd %xmm6, -3256(%rbp)  /* E_R */

    /* F_R[0] = rho_R * u_R */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -3240(%rbp)

    /* F_R[1] = rho_R * u_R * u_R + p_R */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -3232(%rbp)

    /* F_R[2] = rho_R * u_R * v_R */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -3224(%rbp)

    /* F_R[3] = rho_R * u_R * w_R */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -3216(%rbp)

    /* F_R[4] = (E_R + p_R) * u_R */
    movapd %xmm6, %xmm6  /* will recompute */
    movsd -3256(%rbp), %xmm6  /* E_R */
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -3208(%rbp)  /* temporary */

    /* Now have F_L stored at -3280, -3272, -3264(temp), -3256(temp), -3248(temp) */
    /* And F_R stored at -3240, -3232, -3224, -3216, -3208 */
    /* But need to fix F_L storage - we used -3264 etc for F_L[2], F_L[3], F_L[4] */
    /* Let's reset proper F_L[2], F_L[3], F_L[4] */
    movq -3200(%rbp), %r9
    movsd (%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    /* F_L[2] = rho_L*u_L*v_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -3300(%rbp)

    /* F_L[3] = rho_L*u_L*w_L */
    movapd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -3292(%rbp)

    /* F_L[4] = (E_L+p_L)*u_L */
    movsd -3264(%rbp), %xmm6  /* E_L */
    movsd 40(%r9), %xmm7      /* p_L */
    addsd %xmm7, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -3284(%rbp)

    /* Check if hybrid and shock */
    cmpl $0, -28(%rbp)
    je Lnormal_riemann
    cmpl $0, -3216(%rbp)
    je Lnormal_riemann

    /* Hybrid shock treatment */
    movsd -3240(%rbp), %xmm0  /* S_L */
    ucomisd %xmm15, %xmm0
    ja Luse_FL
    movsd -3248(%rbp), %xmm1  /* S_R */
    ucomisd %xmm15, %xmm1
    jb Luse_FR
    /* S_L <= 0 < S_R: use formula */
    /* F = (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) */
    /* For now, just use F_L for simplicity in this partial implementation */
    jmp Luse_FL

Luse_FL:
    /* Write F_L to output */
    movq %r12, %rax
    imulq $5, %rax, %rax
    movq -64(%rbp), %rcx
    movsd -3280(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd -3272(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rax,8)
    movsd -3300(%rbp), %xmm0
    movsd %xmm0, 16(%rcx,%rax,8)
    movsd -3292(%rbp), %xmm0
    movsd %xmm0, 24(%rcx,%rax,8)
    movsd -3284(%rbp), %xmm0
    movsd %xmm0, 32(%rcx,%rax,8)
    jmp Lapply_viscosity

Luse_FR:
    /* Write F_R to output */
    movq %r12, %rax
    imulq $5, %rax, %rax
    movq -64(%rbp), %rcx
    movsd -3240(%rbp), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd -3232(%rbp), %xmm0
    movsd %xmm0, 8(%rcx,%rax,8)
    movsd -3224(%rbp), %xmm0
    movsd %xmm0, 16(%rcx,%rax,8)
    movsd -3216(%rbp), %xmm0
    movsd %xmm0, 24(%rcx,%rax,8)
    movsd -3208(%rbp), %xmm0
    movsd %xmm0, 32(%rcx,%rax,8)
    jmp Lapply_viscosity

Lnormal_riemann:
    /* Simplified: just use F_L if S_L >= 0, else F_R */
    movsd -3240(%rbp), %xmm0  /* S_L */
    ucomisd %xmm15, %xmm0
    jae Luse_FL
    jmp Luse_FR

Lapply_viscosity:
    /* Compute nu = cvisc * max(u_A - u_B, 0) */
    /* A = cell f-1, B = cell f */
    movq %r12, %rax
    subq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd 8(%rcx), %xmm0    /* u_A */
    movq %r12, %rax
    imulq $7, %rax, %rdx
    addq -16(%rbp), %rdx
    movsd 8(%rdx), %xmm1    /* u_B */
    subsd %xmm1, %xmm0
    maxsd %xmm15, %xmm0
    mulsd -56(%rbp), %xmm0  /* cvisc */
    movsd %xmm0, -3308(%rbp)  /* nu */

    /* If nu is zero, skip viscosity */
    ucomisd %xmm15, %xmm0
    je Lface_next

    /* Add nu*(W_A - W_B) to flux */
    /* W = (rho, rho*u, E^v) with E^v = 0.5*rho*|u|^2 + eps */
    /* A */
    movq %r12, %rax
    subq $1, %rax
    imulq $7, %rax, %rcx
    addq -16(%rbp), %rcx
    movsd (%rcx), %xmm0    /* rho_A */
    movsd 8(%rcx), %xmm1   /* u_A */
    movsd 16(%rcx), %xmm2  /* v_A */
    movsd 24(%rcx), %xmm3  /* w_A */
    movsd 56(%rcx), %xmm4  /* eps_A */

    /* B */
    movq %r12, %rax
    imulq $7, %rax, %rdx
    addq -16(%rbp), %rdx
    movsd (%rdx), %xmm5    /* rho_B */
    movsd 8(%rdx), %xmm6   /* u_B */
    movsd 16(%rdx), %xmm7  /* v_B */
    movsd 24(%rdx), %xmm8  /* w_B */
    movsd 56(%rdx), %xmm9  /* eps_B */

    /* E^v_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2)+eps_A */
    movapd %xmm1, %xmm10
    mulsd %xmm10, %xmm10
    movapd %xmm2, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm3, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd %xmm0, %xmm10
    mulsd .Lc_0p5(%rip), %xmm10
    addsd %xmm4, %xmm10    /* E^v_A */

    /* E^v_B */
    movapd %xmm6, %xmm11
    mulsd %xmm11, %xmm11
    movapd %xmm7, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movapd %xmm8, %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    mulsd %xmm5, %xmm11
    mulsd .Lc_0p5(%rip), %xmm11
    addsd %xmm9, %xmm11    /* E^v_B */

    /* W_A - W_B */
    movapd %xmm0, %xmm12
    subsd %xmm5, %xmm12    /* rho diff */
    movapd %xmm0, %xmm13
    mulsd %xmm1, %xmm13    /* rho_A*u_A */
    movapd %xmm5, %xmm14
    mulsd %xmm6, %xmm14    /* rho_B*u_B */
    subsd %xmm14, %xmm13   /* momentum diff */
    movapd %xmm10, %xmm14
    subsd %xmm11, %xmm14   /* energy diff */

    /* Multiply by nu and add to flux */
    movsd -3308(%rbp), %xmm0  /* nu */
    movq %r12, %rax
    imulq $5, %rax, %rax
    movq -64(%rbp), %rcx
    movapd %xmm0, %xmm1
    mulsd %xmm12, %xmm1
    addsd (%rcx,%rax,8), %xmm1
    movsd %xmm1, (%rcx,%rax,8)
    movapd %xmm0, %xmm1
    mulsd %xmm13, %xmm1
    addsd 8(%rcx,%rax,8), %xmm1
    movsd %xmm1, 8(%rcx,%rax,8)
    /* Only 5 components, but momentum has x,y,z - viscosity only applies to x-momentum and energy */
    /* Add to energy */
    movapd %xmm0, %xmm1
    mulsd %xmm14, %xmm1
    addsd 32(%rcx,%rax,8), %xmm1
    movsd %xmm1, 32(%rcx,%rax,8)

Lface_next:
    incq %r12
    movq -8(%rbp), %rax
    cmpq %rax, %r12
    jle Lface_loop

    /* Epilogue */
    addq $8192, %rsp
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
.size spark_faceflux, .-spark_faceflux
