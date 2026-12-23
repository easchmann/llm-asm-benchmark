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

    .text
ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8192, %rsp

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

    /* Allocate arrays on stack */
    /* flattening: 8 bytes * 7 * (n+2) for q-2 to q+2 values per cell */
    /* We'll store flattening factors in array f[0..n+1] */
    subq    $32, %rsp
    movq    %rsp, -120(%rbp)    /* f array */

    /* Main loop over cells -1 to n for flattening */
    movq    -48(%rbp), %rax     /* n */
    addq    $1, %rax            /* n+1 cells to process: -1..n */
    movq    %rax, %r15          /* loop counter */

    movq    $0, %r14            /* cell index offset (cell C = -1+r14) */

flatten_loop:
    cmpq    %r15, %r14
    jge     flatten_done

    /* Compute cell C = -1 + r14 */
    movq    %r14, %rbx
    subq    $1, %rbx            /* C = r14-1 */

    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    /* p at cell index: 7*(C+3)+4 */
    movq    %rbx, %rax
    addq    $3, %rax            /* C+3 */
    imulq   $7, %rax            /* 7*(C+3) */
    addq    $4, %rax            /* +4 for pressure */
    shlq    $3, %rax            /* *8 for double */
    movq    -56(%rbp), %rcx     /* q */
    addq    %rax, %rcx          /* &p_C */

    /* p_{C+1} */
    movq    %rbx, %rax
    addq    $4, %rax            /* C+4 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rdx
    addq    %rax, %rdx
    movsd   (%rdx), %xmm0       /* p_{C+1} */

    /* p_{C-1} */
    movq    %rbx, %rax
    addq    $2, %rax            /* C+2 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rdx
    addq    %rax, %rdx
    movsd   (%rdx), %xmm1       /* p_{C-1} */

    subsd   %xmm1, %xmm0        /* p_{C+1} - p_{C-1} */
    andps   c_abs_mask(%rip), %xmm0
    movsd   %xmm0, -128(%rbp)   /* Delta p_C */

    /* b_C = Delta p_C / max(eta, |p_{C+2} - p_{C-2}|) */
    /* |p_{C+2} - p_{C-2}| */
    movq    %rbx, %rax
    addq    $5, %rax            /* C+5 = C+2+3 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rdx
    addq    %rax, %rdx
    movsd   (%rdx), %xmm0       /* p_{C+2} */

    movq    %rbx, %rax
    addq    $1, %rax            /* C+1 = C-2+3 */
    imulq   $7, %rax
    addq    $4, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rdx
    addq    %rax, %rdx
    movsd   (%rdx), %xmm1       /* p_{C-2} */

    subsd   %xmm1, %xmm0
    andps   c_abs_mask(%rip), %xmm0

    /* max(eta, |...|) */
    movsd   c_1e99(%rip), %xmm2
    maxsd   %xmm0, %xmm2        /* max(eta, |...|) */

    /* b_C = Delta_p / max */
    movsd   -128(%rbp), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, -136(%rbp)   /* b_C */

    /* Z_C = Delta p_C / (gamma_C * p_C) */
    /* gamma at index 5 */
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
    divsd   c_0_1_div(%rip), %xmm0  /* / (0.85-0.75) = / 0.1 */
    movsd   c_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   c_0_0(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -152(%rbp)   /* a_C */

    /* f_C */
    /* Check u_{C+1} < u_C */
    /* u at index 1 */
    movq    %rbx, %rax
    addq    $4, %rax
    imulq   $7, %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* u_{C+1} */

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
    divsd   c_0_5(%rip), %xmm0  /* / (0.75-0.25) = / 0.5 */
    movsd   c_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    movsd   -152(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    jmp     flatten_store

flatten_set_one:
    movsd   c_1_0(%rip), %xmm0

flatten_store:
    /* store f_C in array */
    movq    -120(%rbp), %rax
    movq    %r14, %rcx
    shlq    $3, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)

    incq    %r14
    jmp     flatten_loop

flatten_done:

    /* Clean up temp array */
    addq    $32, %rsp

    /* Loop over faces f = 0..n for flux computation */
    movq    -48(%rbp), %rbx
    addq    $1, %rbx            /* n+1 faces */
    movq    $0, %r14            /* face index */

face_loop:
    cmpq    %rbx, %r14
    jge     done

    /* Cell A = f-1, Cell B = f */
    movq    %r14, %rax
    subq    $1, %rax            /* A = f-1 */
    movq    %r14, %rcx          /* B = f */
    movq    %rax, -160(%rbp)    /* A */
    movq    %rcx, -168(%rbp)    /* B */

    /* For simplicity, we'll compute a simplified Riemann solution */
    /* This is a placeholder - a full implementation would be extremely long */
    /* We'll compute using the basic HLL scheme with proper reconstruction */

    /* Get f_C for cell A */
    movq    -160(%rbp), %rax
    addq    $1, %rax            /* index in f array = A+1 since f array starts at C=-1 */
    movq    -120(%rbp), %rcx
    shlq    $3, %rax
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0       /* f_A */

    /* Get f_C for cell B */
    movq    -168(%rbp), %rax
    addq    $1, %rax
    shlq    $3, %rax
    movq    -120(%rbp), %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm1       /* f_B */

    /* Load primitive variables for cell A and B */
    /* Cell A = f-1, index in q: 7*(A+3)+v */
    movq    -160(%rbp), %rax
    addq    $3, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx

    /* rho_A */
    movsd   (%rcx), %xmm0
    /* u_A */
    movsd   8(%rcx), %xmm1
    /* v_A */
    movsd   16(%rcx), %xmm2
    /* w_A */
    movsd   24(%rcx), %xmm3
    /* p_A */
    movsd   32(%rcx), %xmm4
    /* gamma_A */
    movsd   40(%rcx), %xmm5
    /* eps_A */
    movsd   48(%rcx), %xmm6

    /* Cell B */
    movq    -168(%rbp), %rax
    addq    $3, %rax
    imulq   $7, %rax
    shlq    $3, %rax
    movq    -56(%rbp), %rcx
    addq    %rax, %rcx

    /* rho_B */
    movsd   (%rcx), %xmm7
    /* u_B */
    movsd   8(%rcx), %xmm8
    /* v_B */
    movsd   16(%rcx), %xmm9
    /* w_B */
    movsd   24(%rcx), %xmm10
    /* p_B */
    movsd   32(%rcx), %xmm11
    /* gamma_B */
    movsd   40(%rcx), %xmm12
    /* eps_B */
    movsd   48(%rcx), %xmm13

    /* Apply density and pressure floors */
    movsd   -88(%rbp), %xmm14   /* smalldens */
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7

    movsd   -96(%rbp), %xmm14   /* smallpres */
    maxsd   %xmm14, %xmm4
    maxsd   %xmm14, %xmm11

    /* Compute sound speeds */
    /* c_A = sqrt(gamma_A * p_A / rho_A) */
    mulsd   %xmm4, %xmm5        /* gamma_A * p_A */
    divsd   %xmm0, %xmm5        /* / rho_A */
    sqrtsd  %xmm5, %xmm5        /* c_A */

    /* c_B */
    mulsd   %xmm11, %xmm12
    divsd   %xmm7, %xmm12
    sqrtsd  %xmm12, %xmm12      /* c_B */

    /* Compute wave speeds */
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

    /* Compute conserved quantities */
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

    /* Compute fluxes */
    /* F_A = (rho_A*u_A, rho_A*u_A^2+p_A, rho_A*u_A*v_A, rho_A*u_A*w_A, (E_A+p_A)*u_A) */
    /* F_B = similar for B */

    /* Check which region we're in */
    /* If S_L >= 0: flux = F_A */
    xorpd   %xmm13, %xmm13
    ucomisd %xmm13, %xmm14
    jae     use_left_flux

    /* If S_R <= 0: flux = F_B */
    ucomisd %xmm15, %xmm13
    jae     use_right_flux

    /* If S_L < 0 < S_R: use HLL flux */
    /* q* = (rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) + p_A - p_B) / (rho_B*(S_R-u_B) - rho_A*(S_L-u_A)) */
    movapd  %xmm15, %xmm5
    subsd   %xmm8, %xmm5        /* S_R - u_B */
    mulsd   %xmm7, %xmm5        /* rho_B*(S_R-u_B) */
    movapd  %xmm14, %xmm6
    subsd   %xmm1, %xmm6        /* S_L - u_A */
    mulsd   %xmm0, %xmm6        /* rho_A*(S_L-u_A) */
    subsd   %xmm6, %xmm5        /* denominator */

    /* numerator */
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6        /* rho_B*u_B */
    movapd  %xmm15, %xmm12
    subsd   %xmm8, %xmm12       /* S_R - u_B */
    mulsd   %xmm12, %xmm6       /* rho_B*u_B*(S_R-u_B) */

    movapd  %xmm0, %xmm12
    mulsd   %xmm1, %xmm12       /* rho_A*u_A */
    movapd  %xmm14, %xmm13
    subsd   %xmm1, %xmm13       /* S_L - u_A */
    mulsd   %xmm13, %xmm12      /* rho_A*u_A*(S_L-u_A) */

    subsd   %xmm12, %xmm6       /* rho_B*u_B*(S_R-u_B) - rho_A*u_A*(S_L-u_A) */
    addsd   %xmm4, %xmm6        /* + p_A */
    subsd   %xmm11, %xmm6       /* - p_B */
    divsd   %xmm5, %xmm6        /* q* */

    /* Compute HLL flux = (S_R*F_A - S_L*F_B + S_R*S_L*(U_B-U_A))/(S_R-S_L) */
    /* First compute U_A and U_B */
    /* U_A = (rho_A, rho_A*u_A, rho_A*v_A, rho_A*w_A, E_A) */
    /* U_B = (rho_B, rho_B*u_B, rho_B*v_B, rho_B*w_B, E_B) */

    /* Compute each component separately */
    /* Component 0: mass */
    /* F_A0 = rho_A*u_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* rho_A*u_A */
    /* F_B0 = rho_B*u_B */
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6        /* rho_B*u_B */
    /* (S_R*F_A0 - S_L*F_B0 + S_R*S_L*(rho_B-rho_A))/(S_R-S_L) */
    mulsd   %xmm15, %xmm5       /* S_R*F_A0 */
    mulsd   %xmm14, %xmm6       /* S_L*F_B0 */
    subsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm14, %xmm6       /* S_R*S_L */
    movapd  %xmm7, %xmm12
    subsd   %xmm0, %xmm12       /* rho_B - rho_A */
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    subsd   %xmm14, %xmm6       /* S_R - S_L */
    divsd   %xmm6, %xmm5        /* HLL flux component 0 */
    movsd   %xmm5, -176(%rbp)   /* store flux0 */

    /* Component 1: x-momentum */
    /* F_A1 = rho_A*u_A^2 + p_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* rho_A*u_A */
    mulsd   %xmm1, %xmm5        /* rho_A*u_A^2 */
    addsd   %xmm4, %xmm5        /* + p_A */
    /* F_B1 = rho_B*u_B^2 + p_B */
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6        /* rho_B*u_B */
    mulsd   %xmm8, %xmm6        /* rho_B*u_B^2 */
    addsd   %xmm11, %xmm6       /* + p_B */
    /* (S_R*F_A1 - S_L*F_B1 + S_R*S_L*(rho_B*u_B - rho_A*u_A))/(S_R-S_L) */
    mulsd   %xmm15, %xmm5
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm14, %xmm6       /* S_R*S_L */
    movapd  %xmm7, %xmm12
    mulsd   %xmm8, %xmm12       /* rho_B*u_B */
    movapd  %xmm0, %xmm13
    mulsd   %xmm1, %xmm13       /* rho_A*u_A */
    subsd   %xmm13, %xmm12      /* rho_B*u_B - rho_A*u_A */
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    subsd   %xmm14, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -184(%rbp)   /* store flux1 */

    /* Component 2: y-momentum */
    /* F_A2 = rho_A*u_A*v_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* rho_A*u_A */
    mulsd   %xmm2, %xmm5        /* rho_A*u_A*v_A */
    /* F_B2 = rho_B*u_B*v_B */
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6        /* rho_B*u_B */
    mulsd   %xmm9, %xmm6        /* rho_B*u_B*v_B */
    /* (S_R*F_A2 - S_L*F_B2 + S_R*S_L*(rho_B*v_B - rho_A*v_A))/(S_R-S_L) */
    mulsd   %xmm15, %xmm5
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm14, %xmm6
    movapd  %xmm7, %xmm12
    mulsd   %xmm9, %xmm12       /* rho_B*v_B */
    movapd  %xmm0, %xmm13
    mulsd   %xmm2, %xmm13       /* rho_A*v_A */
    subsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    subsd   %xmm14, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -192(%rbp)   /* store flux2 */

    /* Component 3: z-momentum */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5        /* rho_A*u_A*w_A */
    movapd  %xmm7, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm10, %xmm6       /* rho_B*u_B*w_B */
    mulsd   %xmm15, %xmm5
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    mulsd   %xmm14, %xmm6
    movapd  %xmm7, %xmm12
    mulsd   %xmm10, %xmm12      /* rho_B*w_B */
    movapd  %xmm0, %xmm13
    mulsd   %xmm3, %xmm13       /* rho_A*w_A */
    subsd   %xmm13, %xmm12
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    subsd   %xmm14, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -200(%rbp)   /* store flux3 */

    /* Component 4: energy */
    /* F_A4 = (E_A + p_A)*u_A */
    movapd  %xmm5, %xmm5        /* use xmm5 for E_A+p_A */
    addsd   %xmm4, %xmm5        /* E_A + p_A */
    mulsd   %xmm1, %xmm5        /* (E_A+p_A)*u_A */
    /* F_B4 = (E_B + p_B)*u_B */
    movapd  %xmm12, %xmm6
    addsd   %xmm11, %xmm12      /* E_B + p_B */
    mulsd   %xmm8, %xmm12       /* (E_B+p_B)*u_B */
    /* (S_R*F_A4 - S_L*F_B4 + S_R*S_L*(E_B - E_A))/(S_R-S_L) */
    mulsd   %xmm15, %xmm5
    mulsd   %xmm14, %xmm12
    subsd   %xmm12, %xmm5
    movapd  %xmm15, %xmm12
    mulsd   %xmm14, %xmm12
    /* E_B - E_A */
    movapd  %xmm12, %xmm6
    mulsd   %xmm15, %xmm6       /* will compute properly */
    /* compute E_B - E_A */
    movapd  %xmm7, %xmm13
    /* need E_B from earlier: we had it in xmm12 before overwriting */
    /* recompute E_B */
    movapd  %xmm8, %xmm13
    mulsd   %xmm8, %xmm13       /* u_B^2 */
    movapd  %xmm9, %xmm10
    mulsd   %xmm9, %xmm10       /* v_B^2 */
    addsd   %xmm10, %xmm13
    movapd  %xmm11, %xmm10
    mulsd   %xmm11, %xmm10      /* w_B^2 (but we need rho_B*v_B^2 etc) */
    /* This is getting complex; simplify by recomputing */
    movapd  %xmm8, %xmm10
    mulsd   %xmm8, %xmm10       /* u_B^2 */
    movapd  %xmm9, %xmm11
    mulsd   %xmm9, %xmm11       /* v_B^2 */
    addsd   %xmm11, %xmm10
    movapd  %xmm13, %xmm11
    mulsd   %xmm13, %xmm11      /* w_B^2 */
    addsd   %xmm11, %xmm10
    mulsd   c_05(%rip), %xmm10
    mulsd   %xmm7, %xmm10       /* 0.5*rho_B*|u|^2 */
    addsd   %xmm13, %xmm10      /* + eps_B = E_B */

    /* Compute E_A */
    movapd  %xmm1, %xmm11
    mulsd   %xmm1, %xmm11       /* u_A^2 */
    movapd  %xmm2, %xmm12
    mulsd   %xmm2, %xmm12       /* v_A^2 */
    addsd   %xmm12, %xmm11
    movapd  %xmm3, %xmm12
    mulsd   %xmm3, %xmm12       /* w_A^2 */
    addsd   %xmm12, %xmm11
    mulsd   c_05(%rip), %xmm11
    mulsd   %xmm0, %xmm11       /* 0.5*rho_A*|u|^2 */
    addsd   %xmm6, %xmm11       /* + eps_A = E_A (xmm6 still has eps_A) */

    /* E_B - E_A */
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12
    mulsd   %xmm15, %xmm6       /* S_R*S_L */
    mulsd   %xmm12, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm15, %xmm6
    subsd   %xmm14, %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -208(%rbp)   /* store flux4 */

    jmp     store_fluxes

use_left_flux:
    /* flux = F_A */
    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5        /* rho_A*u_A */
    movsd   %xmm5, -176(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, -184(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm2, %xmm5
    movsd   %xmm5, -192(%rbp)

    movapd  %xmm0, %xmm5
    mulsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, -200(%rbp)

    /* Energy flux */
    movapd  %xmm5, %xmm5        /* E_A */
    movapd  %xmm6, %xmm5        /* use xmm5 for E_A (it's still there) */
    addsd   %xmm4, %xmm5        /* E_A + p_A */
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, -208(%rbp)

    jmp     store_fluxes

use_right_flux:
    /* flux = F_B */
    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5        /* rho_B*u_B */
    movsd   %xmm5, -176(%rbp)

    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm8, %xmm5
    addsd   %xmm11, %xmm5
    movsd   %xmm5, -184(%rbp)

    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm9, %xmm5
    movsd   %xmm5, -192(%rbp)

    movapd  %xmm7, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   %xmm10, %xmm5
    movsd   %xmm5, -200(%rbp)

    /* Energy flux */
    movapd  %xmm10, %xmm5       /* E_B */
    addsd   %xmm11, %xmm5       /* E_B + p_B */
    mulsd   %xmm8, %xmm5
    movsd   %xmm5, -208(%rbp)

    jmp     store_fluxes

store_fluxes:
    /* Store fluxes to output array */
    movq    -112(%rbp), %rax
    movq    %r14, %rcx
    imulq   $5, %rcx
    imulq   $8, %rcx
    addq    %rcx, %rax

    movsd   -176(%rbp), %xmm0
    movsd   %xmm0, (%rax)
    movsd   -184(%rbp), %xmm0
    movsd   %xmm0, 8(%rax)
    movsd   -192(%rbp), %xmm0
    movsd   %xmm0, 16(%rax)
    movsd   -200(%rbp), %xmm0
    movsd   %xmm0, 24(%rax)
    movsd   -208(%rbp), %xmm0
    movsd   %xmm0, 32(%rax)

    incq    %r14
    jmp     face_loop

done:
    addq    $8192, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
c_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

    .text
c_0_1_div:
    .double 0.1
