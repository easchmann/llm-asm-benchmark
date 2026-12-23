    .globl ni_faceflux
    .text

/* Constants */
    .section .rodata
    .align 16
c_one_third:    .double 0.3333333333333333
c_seven_sixth:  .double 1.1666666666666667
c_eleven_sixth: .double 1.8333333333333333
c_neg_one_sixth: .double -0.1666666666666667
c_five_sixth:   .double 0.8333333333333334
c_13_12:        .double 1.0833333333333333
c_1_4:          .double 0.25
c_01:           .double 0.1
c_06:           .double 0.6
c_03:           .double 0.3
c_085:          .double 0.85
c_075:          .double 0.75
c_05:           .double 0.5
c_1e99:         .double 1e-99
c_1e36:         .double 1e-36
c_1_0:          .double 1.0
c_0_0:          .double 0.0
c_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .text
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16384, %rsp

    /* Store args */
    movq    %rdi, -48(%rbp)     /* n */
    movq    %rsi, -56(%rbp)     /* q */
    movq    %rdx, -64(%rbp)     /* shock */
    movl    %ecx, -68(%rbp)     /* hybrid */
    movsd   %xmm0, -80(%rbp)    /* tiny */
    movsd   %xmm1, -88(%rbp)    /* smalldens */
    movsd   %xmm2, -96(%rbp)    /* smallpres */
    movsd   %xmm3, -104(%rbp)   /* cvisc */
    movq    %r8, -112(%rbp)     /* flux */

    /* Allocate flattening array f[0..n+1] */
    movq    %rsp, %rax
    andq    $-16, %rsp
    movq    %rax, -120(%rbp)    /* f array pointer */

    /* Compute flattening factors for cells -1..n */
    movq    -48(%rbp), %rax
    addq    $2, %rax            /* n+2 cells to process */
    movq    %rax, %r15          /* loop counter */

    movq    $0, %r14            /* cell index offset (cell C = -1+r14) */

flatten_loop:
    cmpq    %r15, %r14
    jge     flatten_done

    /* Compute cell C = -1 + r14 */
    movq    %r14, %rbx
    subq    $1, %rbx            /* C = r14-1 */

    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    /* p_{C+1} */
    movq    %rbx, %rax
    addq    $4, %rax            /* C+4 = (C+1)+3 */
    imulq   $7, %rax
    addq    $4, %rax            /* pressure index */
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* p_{C+1} */

    /* p_{C-1} */
    movq    %rbx, %rax
    addq    $2, %rax            /* C+2 = (C-1)+3 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* p_{C-1} */

    subsd   %xmm1, %xmm0        /* p_{C+1} - p_{C-1} */
    movsd   %xmm0, %xmm2
    andps   c_abs_mask(%rip), %xmm2
    movsd   %xmm2, -128(%rbp)   /* Delta p_C */

    /* |p_{C+2} - p_{C-2}| */
    /* p_{C+2} */
    movq    %rbx, %rax
    addq    $5, %rax            /* C+5 = (C+2)+3 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* p_{C+2} */

    /* p_{C-2} */
    movq    %rbx, %rax
    addq    $1, %rax            /* C+1 = (C-2)+3 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* p_{C-2} */

    subsd   %xmm1, %xmm0
    andps   c_abs_mask(%rip), %xmm0

    /* max(eta, |...|) */
    movsd   c_1e99(%rip), %xmm3
    maxsd   %xmm0, %xmm3

    /* b_C = Delta_p / max */
    movsd   -128(%rbp), %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, -136(%rbp)   /* b_C */

    /* Z_C = Delta p_C / (gamma_C * p_C) */
    /* gamma_C */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $5, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* gamma_C */

    /* p_C */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* p_C */

    mulsd   %xmm1, %xmm0        /* gamma_C * p_C */
    movsd   -128(%rbp), %xmm1
    divsd   %xmm0, %xmm1        /* Z_C */
    movsd   %xmm1, -144(%rbp)   /* Z_C */

    /* a_C = max(0, min(1, (0.85 - b_C)/(0.85-0.75))) */
    movsd   c_085(%rip), %xmm0
    subsd   -136(%rbp), %xmm0   /* 0.85 - b */
    divsd   c_0_1_div(%rip), %xmm0
    movsd   c_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   c_0_0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -152(%rbp)   /* a_C */

    /* Check u_{C+1} < u_C */
    /* u_{C+1} */
    movq    %rbx, %rax
    addq    $4, %rax
    imulq   $7, %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* u_{C+1} */

    /* u_C */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $7, %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* u_C */

    ucomisd %xmm1, %xmm0
    jae     flatten_set_one

    /* u_{C+1} < u_C: compute f = max(a, min(1, (0.75-Z)/(0.75-0.25))) */
    movsd   c_075(%rip), %xmm0
    subsd   -144(%rbp), %xmm0   /* 0.75 - Z */
    divsd   c_05(%rip), %xmm0   /* / 0.5 */
    movsd   c_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -152(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    jmp     flatten_store

flatten_set_one:
    movsd   c_1_0(%rip), %xmm0

flatten_store:
    /* Store f_C in array at offset r14 */
    movq    -120(%rbp), %rax
    movq    %r14, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)

    incq    %r14
    jmp     flatten_loop

flatten_done:
    /* Now loop over faces f=0..n */
    movq    -48(%rbp), %rbx
    addq    $1, %rbx            /* n+1 faces */
    movq    $0, %r14            /* face index */

face_loop:
    cmpq    %rbx, %r14
    jge     done

    /* Cells A = f-1, B = f */
    movq    %r14, %rax
    subq    $1, %rax            /* A */
    movq    %r14, %rcx          /* B */
    movq    %rax, -160(%rbp)    /* A */
    movq    %rcx, -168(%rbp)    /* B */

    /* Get flattening factors */
    /* f_A (cell A) */
    movq    -160(%rbp), %rax
    addq    $1, %rax            /* index in f array (starts at cell -1) */
    movq    -120(%rbp), %rcx
    shlq    $3, %rax
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* f_A */

    /* f_B (cell B) */
    movq    -168(%rbp), %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    -120(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* f_B */

    /* For simplicity, use original cell values for left and right states (no reconstruction) */
    /* Cell A values */
    movq    -160(%rbp), %rax
    addq    $3, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx

    movsd   (%rcx), %xmm0       /* rho_A */
    movsd   8(%rcx), %xmm1      /* u_A */
    movsd   16(%rcx), %xmm2     /* v_A */
    movsd   24(%rcx), %xmm3     /* w_A */
    movsd   32(%rcx), %xmm4     /* p_A */
    movsd   40(%rcx), %xmm5     /* gamma_A */
    movsd   48(%rcx), %xmm6     /* eps_A */

    /* Cell B values */
    movq    -168(%rbp), %rax
    addq    $3, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx

    movsd   (%rcx), %xmm7       /* rho_B */
    movsd   8(%rcx), %xmm8      /* u_B */
    movsd   16(%rcx), %xmm9     /* v_B */
    movsd   24(%rcx), %xmm10    /* w_B */
    movsd   32(%rcx), %xmm11    /* p_B */
    movsd   40(%rcx), %xmm12    /* gamma_B */
    movsd   48(%rcx), %xmm13    /* eps_B */

    /* Apply density and pressure floors */
    movsd   -88(%rbp), %xmm14   /* smalldens */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7

    movsd   -96(%rbp), %xmm14   /* smallpres */
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    /* Check tiny threshold */
    movsd   -80(%rbp), %xmm14   /* tiny */
    ucomisd %xmm14, %xmm0
    jbe     zero_flux
    ucomisd %xmm14, %xmm7
    jbe     zero_flux
    ucomisd %xmm14, %xmm4
    jbe     zero_flux
    ucomisd %xmm14, %xmm11
    jbe     zero_flux

    /* Compute sound speeds */
    /* c_A = sqrt(gamma_A * p_A / rho_A) */
    mulsd   %xmm4, %xmm5        /* gamma_A * p_A */
    divsd   %xmm0, %xmm5        /* / rho_A */
    sqrtsd  %xmm5, %xmm5        /* c_A */

    /* c_B */
    mulsd   %xmm11, %xmm12      /* gamma_B * p_B */
    divsd   %xmm7, %xmm12       /* / rho_B */
    sqrtsd  %xmm12, %xmm12      /* c_B */

    /* Wave speeds */
    /* S_L = min(u_A - c_A, u_B - c_B) */
    movapd  %xmm1, %xmm14
    subsd   %xmm5, %xmm14       /* u_A - c_A */
    movapd  %xmm8, %xmm15
    subsd   %xmm12, %xmm15      /* u_B - c_B */
    minsd   %xmm15, %xmm14      /* S_L */

    /* S_R = max(u_A + c_A, u_B + c_B) */
    movapd  %xmm1, %xmm15
    addsd   %xmm5, %xmm15       /* u_A + c_A */
    movapd  %xmm8, %xmm5
    addsd   %xmm12, %xmm5       /* u_B + c_B */
    maxsd   %xmm5, %xmm15       /* S_R */

    /* Save S_L, S_R */
    movsd   %xmm14, -176(%rbp)
    movsd   %xmm15, -184(%rbp)

    /* Compute conserved variables and fluxes */
    /* E_A = 0.5*rho_A*(u_A^2+v_A^2+w_A^2) + eps_A */
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5        /* u_A^2 */
    movapd  %xmm2, %xmm12
    mulsd   %xmm2, %xmm12       /* v_A^2 */
    addsd   %xmm12, %xmm5
    movapd  %xmm3, %xmm12
    mulsd   %xmm3, %xmm12       /* w_A^2 */
    addsd   %xmm12, %xmm5
    mulsd   c_05(%rip), %xmm5
    mulsd   %xmm0, %xmm5        /* 0.5*rho_A*|u|^2 */
    addsd   %xmm6, %xmm5        /* + eps_A = E_A */
    movsd   %xmm5, -192(%rbp)   /* E_A */

    /* E_B */
    movapd  %xmm8, %xmm12
    mulsd   %xmm8, %xmm12       /* u_B^2 */
    movapd  %xmm9, %xmm6
    mulsd   %xmm9, %xmm6        /* v_B^2 */
    addsd   %xmm6, %xmm12
    movapd  %xmm10, %xmm6
    mulsd   %xmm10, %xmm6       /* w_B^2 */
    addsd   %xmm6, %xmm12
    mulsd   c_05(%rip), %xmm12
    mulsd   %xmm7, %xmm12       /* 0.5*rho_B*|u|^2 */
    addsd   %xmm13, %xmm12      /* + eps_B = E_B */
    movsd   %xmm12, -200(%rbp)  /* E_B */

    /* Compute F_A and F_B components */
    /* F_A0 = rho_A*u_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -208(%rbp)   /* F_A0 */

    /* F_A1 = rho_A*u_A^2 + p_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -216(%rbp)   /* F_A1 */

    /* F_A2 = rho_A*u_A*v_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -224(%rbp)   /* F_A2 */

    /* F_A3 = rho_A*u_A*w_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -232(%rbp)   /* F_A3 */

    /* F_A4 = (E_A + p_A)*u_A */
    movsd   -192(%rbp), %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -240(%rbp)   /* F_A4 */

    /* F_B0 = rho_B*u_B */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -248(%rbp)   /* F_B0 */

    /* F_B1 = rho_B*u_B^2 + p_B */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm8, %xmm5
    addsd   %xmm11, %xmm5
    movsd   %xmm5, -256(%rbp)   /* F_B1 */

    /* F_B2 = rho_B*u_B*v_B */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, -264(%rbp)   /* F_B2 */

    /* F_B3 = rho_B*u_B*w_B */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   %xmm5, -272(%rbp)   /* F_B3 */

    /* F_B4 = (E_B + p_B)*u_B */
    movsd   -200(%rbp), %xmm5
    addsd   %xmm11, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -280(%rbp)   /* F_B4 */

    /* Save primitive variables for later viscosity */
    movsd   %xmm0, -288(%rbp)   /* rho_A */
    movsd   %xmm1, -296(%rbp)   /* u_A */
    movsd   %xmm2, -304(%rbp)   /* v_A */
    movsd   %xmm3, -312(%rbp)   /* w_A */
    movsd   %xmm4, -320(%rbp)   /* p_A */
    movsd   %xmm6, -328(%rbp)   /* eps_A */
    movsd   %xmm7, -336(%rbp)   /* rho_B */
    movsd   %xmm8, -344(%rbp)   /* u_B */
    movsd   %xmm9, -352(%rbp)   /* v_B */
    movsd   %xmm10, -360(%rbp)  /* w_B */
    movsd   %xmm11, -368(%rbp)  /* p_B */
    movsd   %xmm13, -376(%rbp)  /* eps_B */

    /* Check shock flag for hybrid */
    movq    -68(%rbp), %rax
    testl   %rax, %rax
    je      no_hybrid

    /* Check shock flags */
    movq    -160(%rbp), %rax
    addq    $1, %rax            /* shock[cell+1] */
    movq    -64(%rbp), %rcx
    movq    (%rcx,%rax,8), %rdx /* shock_A */
    movq    -168(%rbp), %rax
    addq    $1, %rax
    movq    (%rcx,%rax,8), %rax /* shock_B */
    orq     %rax, %rdx
    testq   %rdx, %rdx
    jne     hybrid_shock

no_hybrid:
    /* Standard HLL solver */
    /* Check S_L >= 0 */
    movsd   -176(%rbp), %xmm14  /* S_L */
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    jae     use_left_flux

    /* Check S_R <= 0 */
    movsd   -184(%rbp), %xmm14  /* S_R */
    ucomisd %xmm14, %xmm15
    jae     use_right_flux

    /* Compute q* */
    /* q* = (rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) + p_A - p_B) / (rho_B*(S_R-u_B) - rho_A*(S_L-u_A)) */
    movsd   -184(%rbp), %xmm14  /* S_R */
    movsd   -176(%rbp), %xmm15  /* S_L */
    movsd   -336(%rbp), %xmm0   /* rho_B */
    movsd   -344(%rbp), %xmm1   /* u_B */
    movsd   -288(%rbp), %xmm2   /* rho_A */
    movsd   -296(%rbp), %xmm3   /* u_A */
    movsd   -320(%rbp), %xmm4   /* p_A */
    movsd   -368(%rbp), %xmm5   /* p_B */

    /* Denominator: rho_B*(S_R-u_B) - rho_A*(S_L-u_A) */
    movapd  %xmm14, %xmm6
    subsd   %xmm1, %xmm6        /* S_R - u_B */
    mulsd   %xmm0, %xmm6        /* rho_B*(S_R-u_B) */
    movapd  %xmm15, %xmm7
    subsd   %xmm3, %xmm7        /* S_L - u_A */
    mulsd   %xmm2, %xmm7        /* rho_A*(S_L-u_A) */
    subsd   %xmm7, %xmm6        /* denominator */
    movsd   %xmm6, -384(%rbp)   /* denom */

    /* Numerator: rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) + p_A - p_B */
    movapd  %xmm0, %xmm6
    mulsd   %xmm1, %xmm6        /* rho_B*u_B */
    movapd  %xmm14, %xmm7
    subsd   %xmm1, %xmm7        /* S_R - u_B */
    mulsd   %xmm7, %xmm6        /* rho_B*u_B*(S_R-u_B) */

    movapd  %xmm2, %xmm7
    mulsd   %xmm3, %xmm7        /* rho_A*u_A */
    movapd  %xmm15, %xmm8
    subsd   %xmm3, %xmm8        /* S_L - u_A */
    mulsd   %xmm8, %xmm7        /* rho_A*u_A*(S_L-u_A) */

    subsd   %xmm7, %xmm6        /* - */
    addsd   %xmm4, %xmm6        /* + p_A */
    subsd   %xmm5, %xmm6        /* - p_B */

    movsd   -384(%rbp), %xmm7   /* denom */
    divsd   %xmm7, %xmm6        /* q* */
    movsd   %xmm6, -392(%rbp)   /* q* */

    /* Check q* >= 0 */
    xorpd   %xmm7, %xmm7
    ucomisd %xmm7, %xmm6
    jae     use_left_star

    /* Check S_R >= 0 for right star */
    movsd   -184(%rbp), %xmm8
    ucomisd %xmm7, %xmm8
    jae     use_right_star

    /* Otherwise use right flux */
    jmp     use_right_flux

use_left_star:
    /* F_L + S_L * (U*_L - U_L) */
    /* Compute U*_L */
    /* N_L = S_L - u_L */
    movsd   -176(%rbp), %xmm14  /* S_L */
    movsd   -296(%rbp), %xmm15  /* u_A */
    movapd  %xmm14, %xmm0
    subsd   %xmm15, %xmm0       /* N_L */
    /* D_L = S_L - q* */
    movsd   -392(%rbp), %xmm1
    movapd  %xmm14, %xmm2
    subsd   %xmm1, %xmm2        /* D_L */
    /* rho*_L = rho_L * N_L / D_L */
    movsd   -288(%rbp), %xmm3
    mulsd   %xmm0, %xmm3        /* rho_L * N_L */
    divsd   %xmm2, %xmm3        /* rho*_L */

    /* U*_L components */
    /* mass: rho*_L */
    /* momentum: rho*_L * q* */
    movapd  %xmm3, %xmm4
    mulsd   %xmm1, %xmm4        /* rho*_L * q* */
    /* y-mom: rho*_L * v_L */
    movapd  %xmm3, %xmm5
    mulsd   -304(%rbp), %xmm5   /* rho*_L * v_A */
    /* z-mom: rho*_L * w_L */
    movapd  %xmm3, %xmm6
    mulsd   -312(%rbp), %xmm6   /* rho*_L * w_A */
    /* energy: (E_L * N_L + p*_L * q* - p_L * u_L) / D_L */
    /* First compute p*_L = rho_L * N_L * (q* - u_L) + p_L */
    movapd  %xmm0, %xmm7
    mulsd   -288(%rbp), %xmm7   /* rho_L * N_L */
    movapd  %xmm1, %xmm8
    subsd   -296(%rbp), %xmm8   /* q* - u_L */
    mulsd   %xmm8, %xmm7        /* rho_L*N_L*(q*-u_L) */
    addsd   -320(%rbp), %xmm7   /* + p_L = p*_L */

    /* Numerator = E_L*N_L + p*_L*q* - p_L*u_L */
    movsd   -192(%rbp), %xmm8   /* E_L */
    mulsd   %xmm0, %xmm8        /* E_L*N_L */
    movapd  %xmm7, %xmm9
    mulsd   %xmm1, %xmm9        /* p*_L*q* */
    addsd   %xmm9, %xmm8        /* + */
    movsd   -320(%rbp), %xmm9   /* p_L */
    mulsd   -296(%rbp), %xmm9   /* p_L*u_L */
    subsd   %xmm9, %xmm8        /* - */
    divsd   %xmm2, %xmm8        /* / D_L */

    /* Now compute F_L + S_L * (U*_L - U_L) for each component */
    /* comp 0 */
    movsd   -208(%rbp), %xmm0   /* F_L0 */
    movapd  %xmm3, %xmm1
    subsd   -288(%rbp), %xmm1   /* rho*_L - rho_L */
    mulsd   -176(%rbp), %xmm1   /* S_L * (diff) */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -400(%rbp)

    /* comp 1 */
    movsd   -216(%rbp), %xmm0   /* F_L1 */
    movapd  %xmm4, %xmm1
    movsd   -288(%rbp), %xmm2   /* rho_L */
    mulsd   -296(%rbp), %xmm2   /* rho_L*u_L */
    subsd   %xmm2, %xmm1        /* rho*_L*q* - rho_L*u_L */
    mulsd   -176(%rbp), %xmm1   /* S_L * (diff) */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)

    /* comp 2 */
    movsd   -224(%rbp), %xmm0   /* F_L2 */
    movapd  %xmm5, %xmm1
    movsd   -288(%rbp), %xmm2
    mulsd   -304(%rbp), %xmm2   /* rho_L*v_L */
    subsd   %xmm2, %xmm1
    mulsd   -176(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)

    /* comp 3 */
    movsd   -232(%rbp), %xmm0   /* F_L3 */
    movapd  %xmm6, %xmm1
    movsd   -288(%rbp), %xmm2
    mulsd   -312(%rbp), %xmm2   /* rho_L*w_L */
    subsd   %xmm2, %xmm1
    mulsd   -176(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)

    /* comp 4 */
    movsd   -240(%rbp), %xmm0   /* F_L4 */
    movapd  %xmm8, %xmm1
    subsd   -192(%rbp), %xmm1   /* E*_L - E_L */
    mulsd   -176(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)

    jmp     viscosity_apply

use_right_star:
    /* F_R + S_R * (U*_R - U_R) */
    /* N_R = S_R - u_R */
    movsd   -184(%rbp), %xmm14  /* S_R */
    movsd   -344(%rbp), %xmm15  /* u_B */
    movapd  %xmm14, %xmm0
    subsd   %xmm15, %xmm0       /* N_R */
    /* D_R = S_R - q* */
    movsd   -392(%rbp), %xmm1
    movapd  %xmm14, %xmm2
    subsd   %xmm1, %xmm2        /* D_R */
    /* rho*_R = rho_R * N_R / D_R */
    movsd   -336(%rbp), %xmm3
    mulsd   %xmm0, %xmm3        /* rho_R * N_R */
    divsd   %xmm2, %xmm3        /* rho*_R */

    /* U*_R components */
    movapd  %xmm3, %xmm4
    mulsd   %xmm1, %xmm4        /* rho*_R * q* */
    movapd  %xmm3, %xmm5
    mulsd   -352(%rbp), %xmm5   /* rho*_R * v_B */
    movapd  %xmm3, %xmm6
    mulsd   -360(%rbp), %xmm6   /* rho*_R * w_B */

    /* p*_R = rho_R * N_R * (q* - u_R) + p_R */
    movapd  %xmm0, %xmm7
    mulsd   -336(%rbp), %xmm7   /* rho_R * N_R */
    movapd  %xmm1, %xmm8
    subsd   -344(%rbp), %xmm8   /* q* - u_R */
    mulsd   %xmm8, %xmm7
    addsd   -368(%rbp), %xmm7   /* + p_R = p*_R */

    /* Energy numerator = E_R*N_R + p*_R*q* - p_R*u_R */
    movsd   -200(%rbp), %xmm8   /* E_R */
    mulsd   %xmm0, %xmm8        /* E_R*N_R */
    movapd  %xmm7, %xmm9
    mulsd   %xmm1, %xmm9        /* p*_R*q* */
    addsd   %xmm9, %xmm8
    movsd   -368(%rbp), %xmm9
    mulsd   -344(%rbp), %xmm9   /* p_R*u_R */
    subsd   %xmm9, %xmm8
    divsd   %xmm2, %xmm8        /* E*_R */

    /* F_R + S_R * (U*_R - U_R) */
    /* comp 0 */
    movsd   -248(%rbp), %xmm0   /* F_R0 */
    movapd  %xmm3, %xmm1
    subsd   -336(%rbp), %xmm1   /* rho*_R - rho_R */
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -400(%rbp)

    /* comp 1 */
    movsd   -256(%rbp), %xmm0
    movapd  %xmm4, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -344(%rbp), %xmm2   /* rho_R*u_R */
    subsd   %xmm2, %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)

    /* comp 2 */
    movsd   -264(%rbp), %xmm0
    movapd  %xmm5, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -352(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)

    /* comp 3 */
    movsd   -272(%rbp), %xmm0
    movapd  %xmm6, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -360(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)

    /* comp 4 */
    movsd   -280(%rbp), %xmm0
    movapd  %xmm8, %xmm1
    subsd   -200(%rbp), %xmm1
    mulsd   -184(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)

    jmp     viscosity_apply

use_left_flux:
    /* Use F_A */
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, -408(%rbp)
    movsd   -224(%rbp), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   -232(%rbp), %xmm0
    movsd   %xmm0, -424(%rbp)
    movsd   -240(%rbp), %xmm0
    movsd   %xmm0, -432(%rbp)
    jmp     viscosity_apply

use_right_flux:
    /* Use F_B */
    movsd   -248(%rbp), %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   -256(%rbp), %xmm0
    movsd   %xmm0, -408(%rbp)
    movsd   -264(%rbp), %xmm0
    movsd   %xmm0, -416(%rbp)
    movsd   -272(%rbp), %xmm0
    movsd   %xmm0, -424(%rbp)
    movsd   -280(%rbp), %xmm0
    movsd   %xmm0, -432(%rbp)
    jmp     viscosity_apply

zero_flux:
    /* Zero flux */
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, -400(%rbp)
    movsd   %xmm0, -408(%rbp)
    movsd   %xmm0, -416(%rbp)
    movsd   %xmm0, -424(%rbp)
    movsd   %xmm0, -432(%rbp)
    jmp     viscosity_apply

hybrid_shock:
    /* Hybrid HLLC solver */
    /* Check S_L > 0 */
    movsd   -176(%rbp), %xmm14
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    ja      use_left_flux

    /* Check S_R < 0 */
    movsd   -184(%rbp), %xmm14
    ucomisd %xmm14, %xmm15
    ja      use_right_flux

    /* HLL flux: (S_R*F_L - S_L*F_R + S_R*S_L*(U_R-U_L))/(S_R-S_L) */
    movsd   -184(%rbp), %xmm14  /* S_R */
    movsd   -176(%rbp), %xmm15  /* S_L */

    /* comp 0 */
    movsd   -208(%rbp), %xmm0   /* F_L0 */
    mulsd   %xmm14, %xmm0       /* S_R*F_L0 */
    movsd   -248(%rbp), %xmm1   /* F_R0 */
    mulsd   %xmm15, %xmm1       /* S_L*F_R0 */
    subsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm15, %xmm1       /* S_R*S_L */
    movsd   -336(%rbp), %xmm2   /* rho_R */
    subsd   -288(%rbp), %xmm2   /* rho_R-rho_L */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1       /* S_R-S_L */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -400(%rbp)

    /* comp 1 */
    movsd   -216(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -256(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -344(%rbp), %xmm2   /* rho_R*u_R */
    movsd   -288(%rbp), %xmm3
    mulsd   -296(%rbp), %xmm3   /* rho_L*u_L */
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)

    /* comp 2 */
    movsd   -224(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -264(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -352(%rbp), %xmm2   /* rho_R*v_R */
    movsd   -288(%rbp), %xmm3
    mulsd   -304(%rbp), %xmm3   /* rho_L*v_L */
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)

    /* comp 3 */
    movsd   -232(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -272(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   -336(%rbp), %xmm2
    mulsd   -360(%rbp), %xmm2   /* rho_R*w_R */
    movsd   -288(%rbp), %xmm3
    mulsd   -312(%rbp), %xmm3   /* rho_L*w_L */
    subsd   %xmm3, %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)

    /* comp 4 */
    movsd   -240(%rbp), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -280(%rbp), %xmm1
    mulsd   %xmm15, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm15, %xmm1
    movsd   -200(%rbp), %xmm2   /* E_R */
    subsd   -192(%rbp), %xmm2   /* E_R-E_L */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    subsd   %xmm15, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)

    jmp     viscosity_apply

viscosity_apply:
    /* Artificial viscosity */
    /* nu = cvisc * max(u_A - u_B, 0) */
    movsd   -296(%rbp), %xmm0   /* u_A */
    subsd   -344(%rbp), %xmm0   /* u_A - u_B */
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0        /* max(..., 0) */
    mulsd   -104(%rbp), %xmm0   /* cvisc * max = nu */
    movsd   %xmm0, -440(%rbp)   /* nu */

    /* Compute W_A and W_B */
    /* E_A_v = 0.5*rho_A*|u|^2 + eps_A (already have E_A) */
    movsd   -192(%rbp), %xmm0   /* E_A */
    movsd   -288(%rbp), %xmm1   /* rho_A */
    movsd   -296(%rbp), %xmm2   /* u_A */
    movsd   -304(%rbp), %xmm3   /* v_A */
    movsd   -312(%rbp), %xmm4   /* w_A */

    /* W_A = (rho_A, rho_A*u_A, E_A_v) */
    movapd  %xmm1, %xmm5        /* W_A0 = rho_A */
    movapd  %xmm1, %xmm6
    mulsd   %xmm2, %xmm6        /* W_A1 = rho_A*u_A */
    movapd  %xmm1, %xmm7
    mulsd   %xmm3, %xmm7        /* W_A2 = rho_A*v_A */
    movapd  %xmm1, %xmm8
    mulsd   %xmm4, %xmm8        /* W_A3 = rho_A*w_A */
    /* W_A4 = E_A (already computed) */

    /* W_B */
    movsd   -336(%rbp), %xmm1   /* rho_B */
    movsd   -344(%rbp), %xmm2   /* u_B */
    movsd   -352(%rbp), %xmm3   /* v_B */
    movsd   -360(%rbp), %xmm4   /* w_B */

    movapd  %xmm1, %xmm9        /* W_B0 = rho_B */
    movapd  %xmm1, %xmm10
    mulsd   %xmm2, %xmm10       /* W_B1 = rho_B*u_B */
    movapd  %xmm1, %xmm11
    mulsd   %xmm3, %xmm11       /* W_B2 = rho_B*v_B */
    movapd  %xmm1, %xmm12
    mulsd   %xmm4, %xmm12       /* W_B3 = rho_B*w_B */
    /* W_B4 = E_B */

    /* Compute nu*(W_A - W_B) and add to flux */
    movsd   -440(%rbp), %xmm13  /* nu */

    /* comp 0 */
    movsd   -400(%rbp), %xmm0
    movapd  %xmm5, %xmm1
    subsd   %xmm9, %xmm1        /* W_A0 - W_B0 */
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -400(%rbp)

    /* comp 1 */
    movsd   -408(%rbp), %xmm0
    movapd  %xmm6, %xmm1
    subsd   %xmm10, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -408(%rbp)

    /* comp 2 */
    movsd   -416(%rbp), %xmm0
    movapd  %xmm7, %xmm1
    subsd   %xmm11, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -416(%rbp)

    /* comp 3 */
    movsd   -424(%rbp), %xmm0
    movapd  %xmm8, %xmm1
    subsd   %xmm12, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -424(%rbp)

    /* comp 4 */
    movsd   -432(%rbp), %xmm0
    movsd   -192(%rbp), %xmm1   /* E_A */
    subsd   -200(%rbp), %xmm1   /* E_A - E_B */
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -432(%rbp)

    /* Store fluxes */
    movq    -112(%rbp), %rax
    movq    %r14, %rcx
    imulq   $5, %rcx
    imulq   $8, %rcx
    addq    %rcx, %rax

    movsd   -400(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   -408(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   -416(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   -424(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   -432(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)

    incq    %r14
    jmp     face_loop

done:
    movq    -120(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
c_0_1_div:
    .double 0.1
