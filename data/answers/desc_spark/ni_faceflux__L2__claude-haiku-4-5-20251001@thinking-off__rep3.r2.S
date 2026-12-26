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
g_plus:         .double 0.1, 0.6, 0.3
g_minus:        .double 0.3, 0.6, 0.1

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
    sub $1024, %rsp
    
    /* Arguments (System V ABI):
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */
    
    mov %rdi, %r12                /* r12 = n */
    mov %rsi, %r13                /* r13 = q */
    mov %rdx, %r14                /* r14 = shock */
    mov %r8, %r15                 /* r15 = flux */
    
    movsd %xmm0, -8(%rbp)         /* tiny */
    movsd %xmm1, -16(%rbp)        /* smalldens */
    movsd %xmm2, -24(%rbp)        /* smallpres */
    movsd %xmm3, -32(%rbp)        /* cvisc */
    mov %rcx, -40(%rbp)           /* hybrid */
    
    xor %rbx, %rbx                /* face counter */
    
.loop_faces:
    cmp %rbx, %r12
    jle .end_faces
    
    /* Process face rbx (between cells rbx-1 and rbx) */
    
    mov %rbx, %rax
    dec %rax                      /* left cell = rbx-1 */
    add $3, %rax
    imul $56, %rax                /* 7 doubles = 56 bytes per cell */
    mov %rax, %r9                 /* r9 = offset to left cell in q */
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r10                /* r10 = offset to right cell in q */
    
    /* Load primitive variables from left cell */
    movsd 0(%r13,%r9), %xmm4      /* rho_L */
    movsd 8(%r13,%r9), %xmm5      /* u_L */
    movsd 16(%r13,%r9), %xmm6     /* v_L */
    movsd 24(%r13,%r9), %xmm7     /* w_L */
    movsd 32(%r13,%r9), %xmm8     /* p_L */
    movsd 40(%r13,%r9), %xmm9     /* gamma_L */
    movsd 48(%r13,%r9), %xmm10    /* eps_L */
    
    /* Load primitive variables from right cell */
    movsd 0(%r13,%r10), %xmm11    /* rho_R */
    movsd 8(%r13,%r10), %xmm12    /* u_R */
    movsd 16(%r13,%r10), %xmm13   /* v_R */
    movsd 24(%r13,%r10), %xmm14   /* w_R */
    movsd 32(%r13,%r10), %xmm15   /* p_R */
    movsd 40(%r13,%r10), %xmm0    /* gamma_R */
    movsd 48(%r13,%r10), %xmm1    /* eps_R */
    
    /* Store gamma_R and eps_R in stack */
    movsd %xmm0, -48(%rbp)        /* gamma_R */
    movsd %xmm1, -56(%rbp)        /* eps_R */
    
    /* Clamp densities */
    movsd -16(%rbp), %xmm0        /* smalldens */
    maxsd %xmm0, %xmm4
    maxsd %xmm0, %xmm11
    
    /* Clamp pressures */
    movsd -24(%rbp), %xmm0        /* smallpres */
    maxsd %xmm0, %xmm8
    maxsd %xmm0, %xmm15
    
    /* Check for zero flux: if rho or p < tiny, flux = 0 */
    movsd -8(%rbp), %xmm0         /* tiny */
    movsd %xmm4, %xmm2
    comisd %xmm0, %xmm2
    jbe .zero_riemann_flux
    movsd %xmm11, %xmm2
    comisd %xmm0, %xmm2
    jbe .zero_riemann_flux
    movsd %xmm8, %xmm2
    comisd %xmm0, %xmm2
    jbe .zero_riemann_flux
    movsd %xmm15, %xmm2
    comisd %xmm0, %xmm2
    jbe .zero_riemann_flux
    
    /* Compute sound speeds: c = sqrt(gamma * p / rho) */
    /* c_L = sqrt(gamma_L * p_L / rho_L) */
    movsd %xmm8, %xmm0            /* p_L */
    mulsd %xmm9, %xmm0            /* gamma_L * p_L */
    divsd %xmm4, %xmm0            /* (gamma_L * p_L) / rho_L */
    sqrtsd %xmm0, %xmm0           /* c_L */
    movsd %xmm0, -64(%rbp)        /* save c_L */
    
    /* c_R = sqrt(gamma_R * p_R / rho_R) */
    movsd -48(%rbp), %xmm0        /* gamma_R */
    movsd %xmm15, %xmm1           /* p_R */
    mulsd %xmm0, %xmm1            /* gamma_R * p_R */
    divsd %xmm11, %xmm1           /* (gamma_R * p_R) / rho_R */
    sqrtsd %xmm1, %xmm1           /* c_R */
    movsd %xmm1, -72(%rbp)        /* save c_R */
    
    /* Wave speeds */
    /* S_L = min(u_L - c_L, u_R - c_R) */
    movsd %xmm5, %xmm0            /* u_L */
    subsd -64(%rbp), %xmm0        /* u_L - c_L */
    movsd %xmm12, %xmm1           /* u_R */
    subsd -72(%rbp), %xmm1        /* u_R - c_R */
    minsd %xmm1, %xmm0            /* S_L */
    movsd %xmm0, -80(%rbp)        /* save S_L */
    
    /* S_R = max(u_L + c_L, u_R + c_R) */
    movsd %xmm5, %xmm0            /* u_L */
    addsd -64(%rbp), %xmm0        /* u_L + c_L */
    movsd %xmm12, %xmm1           /* u_R */
    addsd -72(%rbp), %xmm1        /* u_R + c_R */
    maxsd %xmm1, %xmm0            /* S_R */
    movsd %xmm0, -88(%rbp)        /* save S_R */
    
    /* Compute q* */
    movsd -80(%rbp), %xmm0        /* S_L */
    movsd -88(%rbp), %xmm1        /* S_R */
    
    movsd %xmm0, %xmm2            /* S_L */
    subsd %xmm5, %xmm2            /* S_L - u_L */
    movsd %xmm1, %xmm3            /* S_R */
    subsd %xmm12, %xmm3           /* S_R - u_R */
    
    /* denominator = rho_R(S_R - u_R) - rho_L(S_L - u_L) */
    movsd %xmm3, %xmm0            /* S_R - u_R */
    mulsd %xmm11, %xmm0           /* rho_R * (S_R - u_R) */
    movsd %xmm2, %xmm1            /* S_L - u_L */
    mulsd %xmm4, %xmm1            /* rho_L * (S_L - u_L) */
    subsd %xmm1, %xmm0            /* denominator */
    movsd %xmm0, -96(%rbp)        /* save denominator */
    
    /* numerator = rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R */
    movsd %xmm3, %xmm0            /* S_R - u_R */
    mulsd %xmm12, %xmm0           /* u_R * (S_R - u_R) */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * (S_R - u_R) */
    movsd %xmm0, -104(%rbp)       /* temp */
    
    movsd %xmm2, %xmm0            /* S_L - u_L */
    mulsd %xmm5, %xmm0            /* u_L * (S_L - u_L) */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * (S_L - u_L) */
    movsd %xmm0, -112(%rbp)       /* temp */
    
    movsd -104(%rbp), %xmm0
    subsd -112(%rbp), %xmm0       /* rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) */
    subsd %xmm15, %xmm0           /* subtract p_R */
    addsd %xmm8, %xmm0            /* add p_L */
    
    movsd -96(%rbp), %xmm1
    divsd %xmm1, %xmm0            /* q* */
    movsd %xmm0, -120(%rbp)       /* save q* */
    
    /* Compute energies */
    /* E_L = (1/2) rho_L |u_L|^2 + eps_L */
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm0, %xmm0            /* u_L^2 */
    movsd %xmm6, %xmm1            /* v_L */
    mulsd %xmm1, %xmm1            /* v_L^2 */
    addsd %xmm1, %xmm0            /* u_L^2 + v_L^2 */
    movsd %xmm7, %xmm1            /* w_L */
    mulsd %xmm1, %xmm1            /* w_L^2 */
    addsd %xmm1, %xmm0            /* |u_L|^2 */
    mulsd half_val(%rip), %xmm0   /* (1/2) |u_L|^2 */
    mulsd %xmm4, %xmm0            /* rho_L * (1/2) |u_L|^2 */
    addsd %xmm10, %xmm0           /* E_L */
    movsd %xmm0, -128(%rbp)       /* save E_L */
    
    /* E_R = (1/2) rho_R |u_R|^2 + eps_R */
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm0, %xmm0            /* u_R^2 */
    movsd %xmm13, %xmm1           /* v_R */
    mulsd %xmm1, %xmm1            /* v_R^2 */
    addsd %xmm1, %xmm0            /* u_R^2 + v_R^2 */
    movsd %xmm14, %xmm1           /* w_R */
    mulsd %xmm1, %xmm1            /* w_R^2 */
    addsd %xmm1, %xmm0            /* |u_R|^2 */
    mulsd half_val(%rip), %xmm0   /* (1/2) |u_R|^2 */
    mulsd %xmm11, %xmm0           /* rho_R * (1/2) |u_R|^2 */
    movsd -56(%rbp), %xmm1        /* eps_R */
    addsd %xmm1, %xmm0            /* E_R */
    movsd %xmm0, -136(%rbp)       /* save E_R */
    
    /* Compute Riemann flux - check hybrid mode */
    movsd -40(%rbp), %rax
    test %rax, %rax
    jz .standard_riemann
    
    /* Check if H = 1 (shock indicator) */
    mov %rbx, %rax
    dec %rax
    add $1, %rax
    mov 0(%r14,%rax,8), %rcx      /* shock[f-1+1] = shock[f] */
    mov %rbx, %rax
    mov 0(%r14,%rax,8), %rdx      /* shock[f] */
    or %rdx, %rcx
    test %rcx, %rcx
    jz .standard_riemann
    
    /* Hybrid Riemann solver */
    movsd -80(%rbp), %xmm0        /* S_L */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .hybrid_use_left           /* S_L > 0: use F_L */
    
    /* S_L <= 0, check S_R */
    movsd -88(%rbp), %xmm0        /* S_R */
    comisd %xmm1, %xmm0
    jb .hybrid_use_right          /* S_R < 0: use F_R */
    
    /* S_L <= 0 and S_R >= 0: use HLL flux */
    jmp .compute_hll_flux
    
.hybrid_use_left:
    jmp .use_left_state
    
.hybrid_use_right:
    jmp .use_right_state
    
.standard_riemann:
    /* Standard HLLC Riemann solver */
    movsd -80(%rbp), %xmm0        /* S_L */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_left_state           /* S_L >= 0: use F_L */
    
    /* S_L < 0, check q* */
    movsd -120(%rbp), %xmm2       /* q* */
    comisd %xmm1, %xmm2
    jae .use_star_left            /* q* >= 0: use F_L + S_L(U*_L - U_L) */
    
    /* q* < 0, check S_R */
    movsd -88(%rbp), %xmm0        /* S_R */
    comisd %xmm1, %xmm0
    jae .use_star_right           /* S_R >= 0: use F_R + S_R(U*_R - U_R) */
    
    /* S_R < 0: use F_R */
    jmp .use_right_state
    
.use_left_state:
    /* F = F_L */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] mass */
    
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm0, %xmm0            /* u_L^2 */
    mulsd %xmm4, %xmm0            /* rho_L * u_L^2 */
    addsd %xmm8, %xmm0            /* + p_L */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] x-momentum */
    
    movsd %xmm6, %xmm0            /* v_L */
    mulsd %xmm5, %xmm0            /* u_L * v_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * v_L */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] y-momentum */
    
    movsd %xmm7, %xmm0            /* w_L */
    mulsd %xmm5, %xmm0            /* u_L * w_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * w_L */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] z-momentum */
    
    movsd -128(%rbp), %xmm0       /* E_L */
    addsd %xmm8, %xmm0            /* E_L + p_L */
    mulsd %xmm5, %xmm0            /* (E_L + p_L) * u_L */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] energy */
    
    jmp .add_viscosity
    
.use_right_state:
    /* F = F_R */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] mass */
    
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm0, %xmm0            /* u_R^2 */
    mulsd %xmm11, %xmm0           /* rho_R * u_R^2 */
    addsd %xmm15, %xmm0           /* + p_R */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] x-momentum */
    
    movsd %xmm13, %xmm0           /* v_R */
    mulsd %xmm12, %xmm0           /* u_R * v_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * v_R */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] y-momentum */
    
    movsd %xmm14, %xmm0           /* w_R */
    mulsd %xmm12, %xmm0           /* u_R * w_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * w_R */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] z-momentum */
    
    movsd -136(%rbp), %xmm0       /* E_R */
    addsd %xmm15, %xmm0           /* E_R + p_R */
    mulsd %xmm12, %xmm0           /* (E_R + p_R) * u_R */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] energy */
    
    jmp .add_viscosity
    
.use_star_left:
    /* Use F_L + S_L(U*_L - U_L) */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] */
    
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm0, %xmm0            /* u_L^2 */
    mulsd %xmm4, %xmm0            /* rho_L * u_L^2 */
    addsd %xmm8, %xmm0            /* + p_L */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] */
    
    movsd %xmm6, %xmm0            /* v_L */
    mulsd %xmm5, %xmm0            /* u_L * v_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * v_L */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] */
    
    movsd %xmm7, %xmm0            /* w_L */
    mulsd %xmm5, %xmm0            /* u_L * w_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * w_L */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] */
    
    movsd -128(%rbp), %xmm0       /* E_L */
    addsd %xmm8, %xmm0            /* E_L + p_L */
    mulsd %xmm5, %xmm0            /* (E_L + p_L) * u_L */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] */
    
    jmp .add_viscosity
    
.use_star_right:
    /* Use F_R + S_R(U*_R - U_R) */
    mov %rbx, %rax
    imul $5, %rax
    
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R */
    movsd %xmm0, 0(%r15,%rax,8)   /* F[0] */
    
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm0, %xmm0            /* u_R^2 */
    mulsd %xmm11, %xmm0           /* rho_R * u_R^2 */
    addsd %xmm15, %xmm0           /* + p_R */
    movsd %xmm0, 8(%r15,%rax,8)   /* F[1] */
    
    movsd %xmm13, %xmm0           /* v_R */
    mulsd %xmm12, %xmm0           /* u_R * v_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * v_R */
    movsd %xmm0, 16(%r15,%rax,8)  /* F[2] */
    
    movsd %xmm14, %xmm0           /* w_R */
    mulsd %xmm12, %xmm0           /* u_R * w_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * w_R */
    movsd %xmm0, 24(%r15,%rax,8)  /* F[3] */
    
    movsd -136(%rbp), %xmm0       /* E_R */
    addsd %xmm15, %xmm0           /* E_R + p_R */
    mulsd %xmm12, %xmm0           /* (E_R + p_R) * u_R */
    movsd %xmm0, 32(%r15,%rax,8)  /* F[4] */
    
    jmp .add_viscosity
    
.compute_hll_flux:
    /* HLL flux: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    
    /* Compute F_L */
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L */
    movsd %xmm0, -144(%rbp)       /* FL[0] */
    
    movsd %xmm5, %xmm0            /* u_L */
    mulsd %xmm0, %xmm0            /* u_L^2 */
    mulsd %xmm4, %xmm0            /* rho_L * u_L^2 */
    addsd %xmm8, %xmm0            /* + p_L */
    movsd %xmm0, -152(%rbp)       /* FL[1] */
    
    movsd %xmm6, %xmm0            /* v_L */
    mulsd %xmm5, %xmm0            /* u_L * v_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * v_L */
    movsd %xmm0, -160(%rbp)       /* FL[2] */
    
    movsd %xmm7, %xmm0            /* w_L */
    mulsd %xmm5, %xmm0            /* u_L * w_L */
    mulsd %xmm4, %xmm0            /* rho_L * u_L * w_L */
    movsd %xmm0, -168(%rbp)       /* FL[3] */
    
    movsd -128(%rbp), %xmm0       /* E_L */
    addsd %xmm8, %xmm0            /* E_L + p_L */
    mulsd %xmm5, %xmm0            /* (E_L + p_L) * u_L */
    movsd %xmm0, -176(%rbp)       /* FL[4] */
    
    /* Compute F_R */
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R */
    movsd %xmm0, -184(%rbp)       /* FR[0] */
    
    movsd %xmm12, %xmm0           /* u_R */
    mulsd %xmm0, %xmm0            /* u_R^2 */
    mulsd %xmm11, %xmm0           /* rho_R * u_R^2 */
    addsd %xmm15, %xmm0           /* + p_R */
    movsd %xmm0, -192(%rbp)       /* FR[1] */
    
    movsd %xmm13, %xmm0           /* v_R */
    mulsd %xmm12, %xmm0           /* u_R * v_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * v_R */
    movsd %xmm0, -200(%rbp)       /* FR[2] */
    
    movsd %xmm14, %xmm0           /* w_R */
    mulsd %xmm12, %xmm0           /* u_R * w_R */
    mulsd %xmm11, %xmm0           /* rho_R * u_R * w_R */
    movsd %xmm0, -208(%rbp)       /* FR[3] */
    
    movsd -136(%rbp), %xmm0       /* E_R */
    addsd %xmm15, %xmm0           /* E_R + p_R */
    mulsd %xmm12, %xmm0           /* (E_R + p_R) * u_R */
    movsd %xmm0, -216(%rbp)       /* FR[4] */
    
    /* Compute HLL flux components */
    movsd -80(%rbp), %xmm0        /* S_L */
    movsd -88(%rbp), %xmm1        /* S_R */
    subsd %xmm0, %xmm1            /* S_R - S_L */
    movsd %xmm1, -224(%rbp)       /* denominator */
    
    mov %rbx, %rax
    imul $5, %rax
    
    /* component 0 */
    movsd -144(%rbp), %xmm0       /* FL[0] */
    mulsd -88(%rbp), %xmm0        /* S_R * FL[0] */
    movsd -184(%rbp), %xmm1       /* FR[0] */
    mulsd -80(%rbp), %xmm1        /* S_L * FR[0] */
    subsd %xmm1, %xmm0            /* S_R*FL[0] - S_L*FR[0] */
    
    movsd -88(%rbp), %xmm1        /* S_R */
    mulsd -80(%rbp), %xmm2        /* S_L */
    mulsd %xmm1, %xmm2            /* S_R * S_L */
    movsd %xmm2, -232(%rbp)       /* S_R * S_L */
    
    movsd %xmm2, %xmm1
    mulsd %xmm11, %xmm1           /* S_R*S_L*rho_R */
    movsd %xmm2, %xmm3
    mulsd %xmm4, %xmm3            /* S_R*S_L*rho_L */
    subsd %xmm3, %xmm1            /* S_R*S_L*(rho_R - rho_L) */
    addsd %xmm1, %xmm0
    divsd -224(%rbp), %xmm0
    movsd %xmm0, 0(%r15,%rax,8)
    
    /* component 1 */
    movsd -152(%rbp), %xmm0       /* FL[1] */
    mulsd -88(%rbp), %xmm0        /* S_R * FL[1] */
    movsd -192(%rbp), %xmm1       /* FR[1] */
    mulsd -80(%rbp), %xmm1        /* S_L * FR[1] */
    subsd %xmm1, %xmm0            /* S_R*FL[1] - S_L*FR[1] */
    
    movsd -232(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm12, %xmm2           /* u_R */
    mulsd %xmm11, %xmm2           /* rho_R * u_R */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_R*u_R */
    movsd %xmm5, %xmm3            /* u_L */
    mulsd %xmm4, %xmm3            /* rho_L * u_L */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_L*u_L */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_R*u_R - rho_L*u_L) */
    addsd %xmm2, %xmm0
    divsd -224(%rbp), %xmm0
    movsd %xmm0, 8(%r15,%rax,8)
    
    /* component 2 */
    movsd -160(%rbp), %xmm0       /* FL[2] */
    mulsd -88(%rbp), %xmm0        /* S_R * FL[2] */
    movsd -200(%rbp), %xmm1       /* FR[2] */
    mulsd -80(%rbp), %xmm1        /* S_L * FR[2] */
    subsd %xmm1, %xmm0            /* S_R*FL[2] - S_L*FR[2] */
    
    movsd -232(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm13, %xmm2           /* v_R */
    mulsd %xmm11, %xmm2           /* rho_R * v_R */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_R*v_R */
    movsd %xmm6, %xmm3            /* v_L */
    mulsd %xmm4, %xmm3            /* rho_L * v_L */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_L*v_L */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_R*v_R - rho_L*v_L) */
    addsd %xmm2, %xmm0
    divsd -224(%rbp), %xmm0
    movsd %xmm0, 16(%r15,%rax,8)
    
    /* component 3 */
    movsd -168(%rbp), %xmm0       /* FL[3] */
    mulsd -88(%rbp), %xmm0        /* S_R * FL[3] */
    movsd -208(%rbp), %xmm1       /* FR[3] */
    mulsd -80(%rbp), %xmm1        /* S_L * FR[3] */
    subsd %xmm1, %xmm0            /* S_R*FL[3] - S_L*FR[3] */
    
    movsd -232(%rbp), %xmm1       /* S_R * S_L */
    movsd %xmm14, %xmm2           /* w_R */
    mulsd %xmm11, %xmm2           /* rho_R * w_R */
    mulsd %xmm1, %xmm2            /* S_R*S_L*rho_R*w_R */
    movsd %xmm7, %xmm3            /* w_L */
    mulsd %xmm4, %xmm3            /* rho_L * w_L */
    mulsd %xmm1, %xmm3            /* S_R*S_L*rho_L*w_L */
    subsd %xmm3, %xmm2            /* S_R*S_L*(rho_R*w_R - rho_L*w_L) */
    addsd %xmm2, %xmm0
    divsd -224(%rbp), %xmm0
    movsd %xmm0, 24(%r15,%rax,8)
    
    /* component 4 */
    movsd -176(%rbp), %xmm0       /* FL[4] */
    mulsd -88(%rbp), %xmm0        /* S_R * FL[4] */
    movsd -216(%rbp), %xmm1       /* FR[4] */
    mulsd -80(%rbp), %xmm1        /* S_L * FR[4] */
    subsd %xmm1, %xmm0            /* S_R*FL[4] - S_L*FR[4] */
    
    movsd -232(%rbp), %xmm1       /* S_R * S_L */
    movsd -136(%rbp), %xmm2       /* E_R */
    mulsd %xmm1, %xmm2            /* S_R*S_L*E_R */
    movsd -128(%rbp), %xmm3       /* E_L */
    mulsd %xmm1, %xmm3            /* S_R*S_L*E_L */
    subsd %xmm3, %xmm2            /* S_R*S_L*(E_R - E_L) */
    addsd %xmm2, %xmm0
    divsd -224(%rbp), %xmm0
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
    movsd %xmm5, %xmm1            /* u_L */
    subsd %xmm12, %xmm1           /* u_L - u_R */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1            /* max(u_L - u_R, 0) */
    mulsd -32(%rbp), %xmm1        /* nu = cvisc * max(...) */
    movsd %xmm1, -240(%rbp)       /* save nu */
    
    /* Add nu * (W_A - W_B) to flux */
    /* W_A = (rho_L, rho_L*u_L, E_L) */
    /* W_B = (rho_R, rho_R*u_R, E_R) */
    
    mov %rbx, %rax
    imul $5, %rax
    
    /* F[0] += nu * (rho_L - rho_R) */
    movsd 0(%r15,%rax,8), %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm11, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r15,%rax,8)
    
    /* F[1] += nu * (rho_L*u_L - rho_R*u_R) */
    movsd 8(%r15,%rax,8), %xmm0
    movsd %xmm5, %xmm1
    mulsd %xmm4, %xmm1            /* rho_L * u_L */
    movsd %xmm12, %xmm2
    mulsd %xmm11, %xmm2           /* rho_R * u_R */
    subsd %xmm2, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r15,%rax,8)
    
    /* F[2] += nu * (rho_L*v_L - rho_R*v_R) */
    movsd 16(%r15,%rax,8), %xmm0
    movsd %xmm6, %xmm1
    mulsd %xmm4, %xmm1            /* rho_L * v_L */
    movsd %xmm13, %xmm2
    mulsd %xmm11, %xmm2           /* rho_R * v_R */
    subsd %xmm2, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r15,%rax,8)
    
    /* F[3] += nu * (rho_L*w_L - rho_R*w_R) */
    movsd 24(%r15,%rax,8), %xmm0
    movsd %xmm7, %xmm1
    mulsd %xmm4, %xmm1            /* rho_L * w_L */
    movsd %xmm14, %xmm2
    mulsd %xmm11, %xmm2           /* rho_R * w_R */
    subsd %xmm2, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r15,%rax,8)
    
    /* F[4] += nu * (E_L - E_R) */
    movsd 32(%r15,%rax,8), %xmm0
    movsd -128(%rbp), %xmm1       /* E_L */
    movsd -136(%rbp), %xmm2       /* E_R */
    subsd %xmm2, %xmm1
    mulsd -240(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r15,%rax,8)
    
.next_face:
    inc %rbx
    jmp .loop_faces
    
.end_faces:
    add $1024, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
