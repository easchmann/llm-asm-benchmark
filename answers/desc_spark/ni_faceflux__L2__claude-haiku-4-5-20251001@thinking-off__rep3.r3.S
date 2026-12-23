/* x86-64 assembly implementation of ni_faceflux */

.section .rodata
.align 8
eta_val:        .double 1e-99
half_val:       .double 0.5
one_third:      .double 0.333333333333333
five_sixths:    .double 0.833333333333333
eleven_sixths:  .double 1.833333333333333
neg_one_sixth:  .double -0.166666666666667
thirteen_twelfths: .double 1.083333333333333
one_fourth:     .double 0.25
three_eighths:  .double 0.375
one_twelfth:    .double 0.083333333333333
g_plus:         .double 0.1, 0.6, 0.3
g_minus:        .double 0.3, 0.6, 0.1
eps_smooth:     .double 1e-36

.text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $2048, %rsp
    
    /* Arguments (System V ABI):
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       [rsp+8] = flux
    */
    
    mov %rdi, %r12                /* r12 = n */
    mov %rsi, %r13                /* r13 = q */
    mov %rdx, %r14                /* r14 = shock */
    mov %rcx, %r11                /* r11 = hybrid */
    mov 8(%rbp), %r15             /* r15 = flux */
    
    movsd %xmm0, -8(%rbp)         /* tiny */
    movsd %xmm1, -16(%rbp)        /* smalldens */
    movsd %xmm2, -24(%rbp)        /* smallpres */
    movsd %xmm3, -32(%rbp)        /* cvisc */
    
    xor %rbx, %rbx                /* face counter f */
    
.loop_faces:
    cmp %r12, %rbx
    jg .end_faces
    
    /* Process face rbx (between cells A=rbx-1 and B=rbx) */
    
    mov %rbx, %rax
    dec %rax
    add $3, %rax
    imul $56, %rax                /* 7 doubles = 56 bytes per cell */
    mov %rax, %r9                 /* r9 = offset to left cell (A) in q */
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r10                /* r10 = offset to right cell (B) in q */
    
    /* Load primitive variables from cell A (left) */
    movsd 0(%r13,%r9), %xmm4      /* rho_A */
    movsd 8(%r13,%r9), %xmm5      /* u_A */
    movsd 16(%r13,%r9), %xmm6     /* v_A */
    movsd 24(%r13,%r9), %xmm7     /* w_A */
    movsd 32(%r13,%r9), %xmm8     /* p_A */
    movsd 40(%r13,%r9), %xmm9     /* gamma_A */
    movsd 48(%r13,%r9), %xmm10    /* eps_A */
    
    /* Load primitive variables from cell B (right) */
    movsd 0(%r13,%r10), %xmm11    /* rho_B */
    movsd 8(%r13,%r10), %xmm12    /* u_B */
    movsd 16(%r13,%r10), %xmm13   /* v_B */
    movsd 24(%r13,%r10), %xmm14   /* w_B */
    movsd 32(%r13,%r10), %xmm15   /* p_B */
    movsd 40(%r13,%r10), %xmm0    /* gamma_B */
    movsd 48(%r13,%r10), %xmm1    /* eps_B */
    
    /* Store for later use */
    movsd %xmm0, -40(%rbp)        /* gamma_B */
    movsd %xmm1, -48(%rbp)        /* eps_B */
    
    /* Face state setup: use unreconstructed values for now */
    /* (Full implementation would do WENO reconstruction here) */
    
    /* Clamp densities and pressures */
    movsd -16(%rbp), %xmm0        /* smalldens */
    maxsd %xmm0, %xmm4
    maxsd %xmm0, %xmm11
    
    movsd -24(%rbp), %xmm0        /* smallpres */
    maxsd %xmm0, %xmm8
    maxsd %xmm0, %xmm15
    
    /* Check for zero flux: if rho or p < tiny */
    movsd -8(%rbp), %xmm0         /* tiny */
    comisd %xmm0, %xmm4
    jbe .zero_riemann_flux
    comisd %xmm0, %xmm11
    jbe .zero_riemann_flux
    comisd %xmm0, %xmm8
    jbe .zero_riemann_flux
    comisd %xmm0, %xmm15
    jbe .zero_riemann_flux
    
    /* Compute sound speeds: c = sqrt(gamma * p / rho) */
    /* c_A */
    movsd %xmm8, %xmm0            /* p_A */
    mulsd %xmm9, %xmm0            /* gamma_A * p_A */
    divsd %xmm4, %xmm0            /* (gamma_A * p_A) / rho_A */
    sqrtsd %xmm0, %xmm0           /* c_A */
    movsd %xmm0, -56(%rbp)        /* save c_A */
    
    /* c_B */
    movsd %xmm15, %xmm0           /* p_B */
    mulsd -40(%rbp), %xmm0        /* gamma_B * p_B */
    divsd %xmm11, %xmm0           /* (gamma_B * p_B) / rho_B */
    sqrtsd %xmm0, %xmm0           /* c_B */
    movsd %xmm0, -64(%rbp)        /* save c_B */
    
    /* Wave speeds */
    /* S_L = min(u_A - c_A, u_B - c_B) */
    movsd %xmm5, %xmm0            /* u_A */
    subsd -56(%rbp), %xmm0        /* u_A - c_A */
    movsd %xmm12, %xmm1           /* u_B */
    subsd -64(%rbp), %xmm1        /* u_B - c_B */
    minsd %xmm1, %xmm0            /* S_L */
    movsd %xmm0, -72(%rbp)        /* save S_L */
    
    /* S_R = max(u_A + c_A, u_B + c_B) */
    movsd %xmm5, %xmm0            /* u_A */
    addsd -56(%rbp), %xmm0        /* u_A + c_A */
    movsd %xmm12, %xmm1           /* u_B */
    addsd -64(%rbp), %xmm1        /* u_B + c_B */
    maxsd %xmm1, %xmm0            /* S_R */
    movsd %xmm0, -80(%rbp)        /* save S_R */
    
    /* Compute q* */
    movsd -72(%rbp), %xmm0        /* S_L */
    movsd -80(%rbp), %xmm1        /* S_R */
    
    movsd %xmm0, %xmm2            /* S_L */
    subsd %xmm5, %xmm2            /* S_L - u_A */
    movsd %xmm1, %xmm3            /* S_R */
    subsd %xmm12, %xmm3           /* S_R - u_B */
    
    /* denominator = rho_B(S_R - u_B) - rho_A(S_L - u_A) */
    movsd %xmm3, %xmm0            /* S_R - u_B */
    mulsd %xmm11, %xmm0           /* rho_B * (S_R - u_B) */
    movsd %xmm2, %xmm1            /* S_L - u_A */
    mulsd %xmm4, %xmm1            /* rho_A * (S_L - u_A) */
    subsd %xmm1, %xmm0            /* denominator */
    movsd %xmm0, -88(%rbp)        /* save denominator */
    
    /* numerator = rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A) + p_A - p_B */
    movsd %xmm3, %xmm0            /* S_R - u_B */
    mulsd %xmm12, %xmm0           /* u_B * (S_R - u_B) */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * (S_R - u_B) */
    
    movsd %xmm2, %xmm1            /* S_L - u_A */
    mulsd %xmm5, %xmm1            /* u_A * (S_L - u_A) */
    mulsd %xmm4, %xmm1            /* rho_A * u_A * (S_L - u_A) */
    
    subsd %xmm1, %xmm0            /* rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A) */
    subsd %xmm15, %xmm0           /* subtract p_B */
    addsd %xmm8, %xmm0            /* add p_A */
    
    movsd -88(%rbp), %xmm1
    divsd %xmm1, %xmm0            /* q* */
    movsd %xmm0, -96(%rbp)        /* save q* */
    
    /* Compute total energies */
    /* E_A = (1/2) rho_A |u_A|^2 + eps_A */
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm0, %xmm0            /* u_A^2 */
    movsd %xmm6, %xmm1            /* v_A */
    mulsd %xmm1, %xmm1            /* v_A^2 */
    addsd %xmm1, %xmm0            /* u_A^2 + v_A^2 */
    movsd %xmm7, %xmm1            /* w_A */
    mulsd %xmm1, %xmm1            /* w_A^2 */
    addsd %xmm1, %xmm0            /* |u_A|^2 */
    mulsd half_val(%rip), %xmm0   /* (1/2) |u_A|^2 */
    mulsd %xmm4, %xmm0            /* rho_A * (1/2) |u_A|^2 */
    addsd %xmm10, %xmm0           /* E_A */
    movsd %xmm0, -104(%rbp)       /* save E_A */
    
    /* E_B = (1/2) rho_B |u_B|^2 + eps_B */
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm0, %xmm0            /* u_B^2 */
    movsd %xmm13, %xmm1           /* v_B */
    mulsd %xmm1, %xmm1            /* v_B^2 */
    addsd %xmm1, %xmm0            /* u_B^2 + v_B^2 */
    movsd %xmm14, %xmm1           /* w_B */
    mulsd %xmm1, %xmm1            /* w_B^2 */
    addsd %xmm1, %xmm0            /* |u_B|^2 */
    mulsd half_val(%rip), %xmm0   /* (1/2) |u_B|^2 */
    mulsd %xmm11, %xmm0           /* rho_B * (1/2) |u_B|^2 */
    movsd -48(%rbp), %xmm1        /* eps_B */
    addsd %xmm1, %xmm0            /* E_B */
    movsd %xmm0, -112(%rbp)       /* save E_B */
    
    /* Compute Riemann flux - check hybrid mode */
    test %r11, %r11
    jz .standard_riemann
    
    /* Check if H = 1 (shock indicator) */
    mov %rbx, %rax
    mov 0(%r14,%rax,8), %rcx      /* shock[f] for right cell */
    dec %rax
    mov 0(%r14,%rax,8), %rdx      /* shock[f-1] for left cell */
    or %rdx, %rcx
    test %rcx, %rcx
    jz .standard_riemann
    
    /* Hybrid Riemann solver */
    movsd -72(%rbp), %xmm0        /* S_L */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hybrid_use_left           /* S_L > 0: use F_A */
    
    /* S_L <= 0, check S_R */
    movsd -80(%rbp), %xmm0        /* S_R */
    comisd %xmm1, %xmm0
    jb .hybrid_use_right          /* S_R < 0: use F_B */
    
    /* S_L <= 0 and S_R >= 0: use HLL flux */
    jmp .compute_hll_flux
    
.hybrid_use_left:
    jmp .use_left_state
    
.hybrid_use_right:
    jmp .use_right_state
    
.standard_riemann:
    /* Standard HLLC Riemann solver */
    movsd -72(%rbp), %xmm0        /* S_L */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_state           /* S_L >= 0: use F_A */
    
    /* S_L < 0, check q* */
    movsd -96(%rbp), %xmm2        /* q* */
    comisd %xmm1, %xmm2
    jae .use_star_left            /* q* >= 0: use F_A + S_L(U*_A - U_A) */
    
    /* q* < 0, check S_R */
    movsd -80(%rbp), %xmm0        /* S_R */
    comisd %xmm1, %xmm0
    jae .use_star_right           /* S_R >= 0: use F_B + S_R(U*_B - U_B) */
    
    /* S_R < 0: use F_B */
    jmp .use_right_state
    
.use_left_state:
    /* F = F_A */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] mass */
    
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm0, %xmm0            /* u_A^2 */
    mulsd %xmm4, %xmm0            /* rho_A * u_A^2 */
    addsd %xmm8, %xmm0            /* + p_A */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] x-momentum */
    
    movsd %xmm6, %xmm0            /* v_A */
    mulsd %xmm5, %xmm0            /* u_A * v_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * v_A */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] y-momentum */
    
    movsd %xmm7, %xmm0            /* w_A */
    mulsd %xmm5, %xmm0            /* u_A * w_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * w_A */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] z-momentum */
    
    movsd -104(%rbp), %xmm0       /* E_A */
    addsd %xmm8, %xmm0            /* E_A + p_A */
    mulsd %xmm5, %xmm0            /* (E_A + p_A) * u_A */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] energy */
    
    jmp .add_viscosity
    
.use_right_state:
    /* F = F_B */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] mass */
    
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm0, %xmm0            /* u_B^2 */
    mulsd %xmm11, %xmm0           /* rho_B * u_B^2 */
    addsd %xmm15, %xmm0           /* + p_B */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] x-momentum */
    
    movsd %xmm13, %xmm0           /* v_B */
    mulsd %xmm12, %xmm0           /* u_B * v_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * v_B */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] y-momentum */
    
    movsd %xmm14, %xmm0           /* w_B */
    mulsd %xmm12, %xmm0           /* u_B * w_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * w_B */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] z-momentum */
    
    movsd -112(%rbp), %xmm0       /* E_B */
    addsd %xmm15, %xmm0           /* E_B + p_B */
    mulsd %xmm12, %xmm0           /* (E_B + p_B) * u_B */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] energy */
    
    jmp .add_viscosity
    
.use_star_left:
    /* Use F_A + S_L(U*_A - U_A) */
    /* For now, approximate as F_A */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] */
    
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm0, %xmm0            /* u_A^2 */
    mulsd %xmm4, %xmm0            /* rho_A * u_A^2 */
    addsd %xmm8, %xmm0            /* + p_A */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] */
    
    movsd %xmm6, %xmm0            /* v_A */
    mulsd %xmm5, %xmm0            /* u_A * v_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * v_A */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] */
    
    movsd %xmm7, %xmm0            /* w_A */
    mulsd %xmm5, %xmm0            /* u_A * w_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * w_A */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] */
    
    movsd -104(%rbp), %xmm0       /* E_A */
    addsd %xmm8, %xmm0            /* E_A + p_A */
    mulsd %xmm5, %xmm0            /* (E_A + p_A) * u_A */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] */
    
    jmp .add_viscosity
    
.use_star_right:
    /* Use F_B + S_R(U*_B - U_B) */
    /* For now, approximate as F_B */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] */
    
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm0, %xmm0            /* u_B^2 */
    mulsd %xmm11, %xmm0           /* rho_B * u_B^2 */
    addsd %xmm15, %xmm0           /* + p_B */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] */
    
    movsd %xmm13, %xmm0           /* v_B */
    mulsd %xmm12, %xmm0           /* u_B * v_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * v_B */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] */
    
    movsd %xmm14, %xmm0           /* w_B */
    mulsd %xmm12, %xmm0           /* u_B * w_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * w_B */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] */
    
    movsd -112(%rbp), %xmm0       /* E_B */
    addsd %xmm15, %xmm0           /* E_B + p_B */
    mulsd %xmm12, %xmm0           /* (E_B + p_B) * u_B */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] */
    
    jmp .add_viscosity
    
.compute_hll_flux:
    /* HLL flux: (S_R F_A - S_L F_B + S_R S_L (U_B - U_A)) / (S_R - S_L) */
    
    /* Compute F_A */
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A */
    movsd %xmm0, -120(%rbp)       /* FA[0] */
    
    movsd %xmm5, %xmm0            /* u_A */
    mulsd %xmm0, %xmm0            /* u_A^2 */
    mulsd %xmm4, %xmm0            /* rho_A * u_A^2 */
    addsd %xmm8, %xmm0            /* + p_A */
    movsd %xmm0, -128(%rbp)       /* FA[1] */
    
    movsd %xmm6, %xmm0            /* v_A */
    mulsd %xmm5, %xmm0            /* u_A * v_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * v_A */
    movsd %xmm0, -136(%rbp)       /* FA[2] */
    
    movsd %xmm7, %xmm0            /* w_A */
    mulsd %xmm5, %xmm0            /* u_A * w_A */
    mulsd %xmm4, %xmm0            /* rho_A * u_A * w_A */
    movsd %xmm0, -144(%rbp)       /* FA[3] */
    
    movsd -104(%rbp), %xmm0       /* E_A */
    addsd %xmm8, %xmm0            /* E_A + p_A */
    mulsd %xmm5, %xmm0            /* (E_A + p_A) * u_A */
    movsd %xmm0, -152(%rbp)       /* FA[4] */
    
    /* Compute F_B */
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B */
    movsd %xmm0, -160(%rbp)       /* FB[0] */
    
    movsd %xmm12, %xmm0           /* u_B */
    mulsd %xmm0, %xmm0            /* u_B^2 */
    mulsd %xmm11, %xmm0           /* rho_B * u_B^2 */
    addsd %xmm15, %xmm0           /* + p_B */
    movsd %xmm0, -168(%rbp)       /* FB[1] */
    
    movsd %xmm13, %xmm0           /* v_B */
    mulsd %xmm12, %xmm0           /* u_B * v_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * v_B */
    movsd %xmm0, -176(%rbp)       /* FB[2] */
    
    movsd %xmm14, %xmm0           /* w_B */
    mulsd %xmm12, %xmm0           /* u_B * w_B */
    mulsd %xmm11, %xmm0           /* rho_B * u_B * w_B */
    movsd %xmm0, -184(%rbp)       /* FB[3] */
    
    movsd -112(%rbp), %xmm0       /* E_B */
    addsd %xmm15, %xmm0           /* E_B + p_B */
    mulsd %xmm12, %xmm0           /* (E_B + p_B) * u_B */
    movsd %xmm0, -192(%rbp)       /* FB[4] */
    
    /* Compute HLL flux components */
    movsd -72(%rbp), %xmm0        /* S_L */
    movsd -80(%rbp), %xmm1        /* S_R */
    subsd %xmm0, %xmm1            /* S_R - S_L */
    movsd %xmm1, -200(%rbp)       /* denominator */
    
    mov %rbx, %rax
    imul $5, %rax
    
    /* component 0 */
    movsd -120(%rbp), %xmm0       /* FA[0] */
    mulsd -80(%rbp), %xmm0        /* S_R * FA[0] */
    movsd -160(%rbp), %xmm1       /* FB[0] */
    mulsd -72(%rbp), %xmm1        /* S_L * FB[0] */
    subsd %xmm1, %xmm0            /* S_R*FA[0] - S_L*FB[0] */
    
    movsd -80(%rbp), %xmm1        /* S_R */
    mulsd -72(%rbp), %xmm2        /* S_L */
    mulsd %xmm1, %xmm2            /* S_R * S_L */
    movsd %xmm2, -208(%rbp)       /* S_R * S_L */
    
    movsd %xmm2, %xmm1
    mulsd %xmm11, %xmm1           /* S_R*S_L*rho_B */
    movsd %xmm2, %xmm3
    mulsd %xmm4, %xmm3            /* S_R*S_L*rho_A */
    subsd %xmm3, %xmm1            /* S_R*S_L*(rho_B - rho_A) */
    addsd %xmm1, %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, 0(%r15,%rax,8)
    
    /* component 1 */
    movsd -128(%rbp), %xmm0       /* FA[1] */
    mulsd -80(%rbp), %xmm0        /* S_R * FA[1] */
    movsd -168(%rbp), %xmm1       /* FB[1] */
    mulsd -72(%rbp), %xmm1        /* S_L * FB[1] */
    subsd %xmm1, %xmm0            /* S_R*FA[1] - S_L*FB[1] */
    
    movsd -208(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm12, %xmm2           /* u_B */
    mulsd %xmm11, %xmm2           /* rho_B * u_B */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_B*u_B */
    movsd %xmm5, %xmm3            /* u_A */
    mulsd %xmm4, %xmm3            /* rho_A * u_A */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_A*u_A */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_B*u_B - rho_A*u_A) */
    addsd %xmm2, %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax,8)
    
    /* component 2 */
    movsd -136(%rbp), %xmm0       /* FA[2] */
    mulsd -80(%rbp), %xmm0        /* S_R * FA[2] */
    movsd -176(%rbp), %xmm1       /* FB[2] */
    mulsd -72(%rbp), %xmm1        /* S_L * FB[2] */
    subsd %xmm1, %xmm0            /* S_R*FA[2] - S_L*FB[2] */
    
    movsd -208(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm13, %xmm2           /* v_B */
    mulsd %xmm11, %xmm2           /* rho_B * v_B */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_B*v_B */
    movsd %xmm6, %xmm3            /* v_A */
    mulsd %xmm4, %xmm3            /* rho_A * v_A */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_A*v_A */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_B*v_B - rho_A*v_A) */
    addsd %xmm2, %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax,8)
    
    /* component 3 */
    movsd -144(%rbp), %xmm0       /* FA[3] */
    mulsd -80(%rbp), %xmm0        /* S_R * FA[3] */
    movsd -184(%rbp), %xmm1       /* FB[3] */
    mulsd -72(%rbp), %xmm1        /* S_L * FB[3] */
    subsd %xmm1, %xmm0            /* S_R*FA[3] - S_L*FB[3] */
    
    movsd -208(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm14, %xmm2           /* w_B */
    mulsd %xmm11, %xmm2           /* rho_B * w_B */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_B*w_B */
    movsd %xmm7, %xmm3            /* w_A */
    mulsd %xmm4, %xmm3            /* rho_A * w_A */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_A*w_A */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_B*w_B - rho_A*w_A) */
    addsd %xmm2, %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax,8)
    
    /* component 4 */
    movsd -152(%rbp), %xmm0       /* FA[4] */
    mulsd -80(%rbp), %xmm0        /* S_R * FA[4] */
    movsd -192(%rbp), %xmm1       /* FB[4] */
    mulsd -72(%rbp), %xmm1        /* S_L * FB[4] */
    subsd %xmm1, %xmm0            /* S_R*FA[4] - S_L*FB[4] */
    
    movsd -208(%rbp), %xmm1       /* S_R * S_L */
    movsd -112(%rbp), %xmm2       /* E_B */
    mulsd %xmm1, %xmm2            /* S_R*S_L*E_B */
    movsd -104(%rbp), %xmm3       /* E_A */
    mulsd %xmm1, %xmm3            /* S_R*S_L*E_A */
    subsd %xmm3, %xmm2            /* S_R*S_L*(E_B - E_A) */
    addsd %xmm2, %xmm0
    divsd -200(%rbp), %xmm0
    movsd %xmm0, 32(%r15,%rax,8)
    
    jmp .add_viscosity
    
.zero_riemann_flux:
    mov %rbx, %rax
    imul $5, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r15,%rax,8)
    movsd %xmm0, 8(%r15,%rax,8)
    movsd %xmm0, 16(%r15,%rax,8)
    movsd %xmm0, 24(%r15,%rax,8)
    movsd %xmm0, 32(%r15,%rax,8)
    
.add_viscosity:
    /* Add artificial viscosity: F^v = F^R + nu(W_A - W_B) */
    movsd -32(%rbp), %xmm0        /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .next_face
    
    /* Compute nu = cvisc * max(u_A - u_B, 0) */
    movsd %xmm5, %xmm1            /* u_A */
    subsd %xmm12, %xmm1           /* u_A - u_B */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1            /* max(u_A - u_B, 0) */
    mulsd -32(%rbp), %xmm1        /* nu = cvisc * max(...) */
    movsd %xmm1, -216(%rbp)       /* save nu */
    
    /* Add nu * (W_A - W_B) to flux */
    
    mov %rbx, %rax
    imul $5, %rax
    
    /* F[0] += nu * (rho_A - rho_B) */
    movsd 0(%r15,%rax,8), %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm11, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r15,%rax,8)
    
    /* F[1] += nu * (rho_A*u_A - rho_B*u_B) */
    movsd 8(%r15,%rax,8), %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1            /* rho_A * u_A */
    movsd %xmm12, %xmm2
    mulsd %xmm11, %xmm2           /* rho_B * u_B */
    subsd %xmm2, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r15,%rax,8)
    
    /* F[2] += nu * (rho_A*v_A - rho_B*v_B) */
    movsd 16(%r15,%rax,8), %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm4, %xmm1            /* rho_A * v_A */
    movsd %xmm13, %xmm2
    mulsd %xmm11, %xmm2           /* rho_B * v_B */
    subsd %xmm2, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r15,%rax,8)
    
    /* F[3] += nu * (rho_A*w_A - rho_B*w_B) */
    movsd 24(%r15,%rax,8), %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm4, %xmm1            /* rho_A * w_A */
    movsd %xmm14, %xmm2
    mulsd %xmm11, %xmm2           /* rho_B * w_B */
    subsd %xmm2, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r15,%rax,8)
    
    /* F[4] += nu * (E_A - E_B) */
    movsd 32(%r15,%rax,8), %xmm0
    movsd -104(%rbp), %xmm1       /* E_A */
    movsd -112(%rbp), %xmm2       /* E_B */
    subsd %xmm2, %xmm1
    mulsd -216(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r15,%rax,8)
    
.next_face:
    inc %rbx
    jmp .loop_faces
    
.end_faces:
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
