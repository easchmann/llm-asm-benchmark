/* x86-64 assembly implementation of ni_faceflux */
.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp           /* allocate stack space for local variables */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments (System V AMD64 ABI):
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
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = q */
    mov %rdx, %r14           /* r14 = shock */
    mov %rcx, %r15           /* r15 = hybrid */
    mov %r8, %rbx            /* rbx = flux */
    
    movsd %xmm0, -8(%rbp)    /* tiny */
    movsd %xmm1, -16(%rbp)   /* smalldens */
    movsd %xmm2, -24(%rbp)   /* smallpres */
    movsd %xmm3, -32(%rbp)   /* cvisc */
    
    /* 0.5 as double */
    movsd .L_half(%rip), %xmm11
    
    /* Loop over faces f = 0 to n */
    xor %r10, %r10           /* r10 = f (face counter) */
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_done
    
    /* For face f, compute flux between cells A=f-1 and B=f */
    mov %r10, %rcx
    sub $1, %rcx             /* rcx = A = f-1 */
    mov %r10, %rdx           /* rdx = B = f */
    
    /* Compute cell offsets: offset = 7*8*(cell_index + 3) */
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax           /* 7 * 8 = 56 bytes per cell */
    mov %rax, %r8            /* r8 = offset for cell A */
    
    mov %rdx, %rax
    add $3, %rax
    imul $56, %rax
    mov %rax, %r9            /* r9 = offset for cell B */
    
    /* Get shock indicators: H = (shock[A+1] != 0) or (shock[B+1] != 0) */
    mov %rcx, %rax
    add $1, %rax
    mov (%r14,%rax,8), %r11  /* shock[A+1] */
    
    mov %rdx, %rax
    add $1, %rax
    mov (%r14,%rax,8), %rax  /* shock[B+1] */
    or %rax, %r11            /* H = shock_A or shock_B */
    mov %r11, -48(%rbp)      /* save H */
    
    /* Load cell states for cells A and B */
    movsd (%r13,%r8), %xmm4  /* rho_A */
    movsd 8(%r13,%r8), %xmm5 /* u_A */
    movsd 16(%r13,%r8), %xmm6 /* v_A */
    movsd 24(%r13,%r8), %xmm7 /* w_A */
    movsd 32(%r13,%r8), %xmm8 /* p_A */
    movsd 40(%r13,%r8), %xmm9 /* gamma_A */
    movsd 48(%r13,%r8), %xmm10 /* eps_A */
    
    movsd %xmm4, -56(%rbp)   /* store rho_A */
    movsd %xmm5, -64(%rbp)   /* store u_A */
    movsd %xmm6, -72(%rbp)   /* store v_A */
    movsd %xmm7, -80(%rbp)   /* store w_A */
    movsd %xmm8, -88(%rbp)   /* store p_A */
    movsd %xmm9, -96(%rbp)   /* store gamma_A */
    movsd %xmm10, -104(%rbp) /* store eps_A */
    
    movsd (%r13,%r9), %xmm4  /* rho_B */
    movsd 8(%r13,%r9), %xmm5 /* u_B */
    movsd 16(%r13,%r9), %xmm6 /* v_B */
    movsd 24(%r13,%r9), %xmm7 /* w_B */
    movsd 32(%r13,%r9), %xmm8 /* p_B */
    movsd 40(%r13,%r9), %xmm9 /* gamma_B */
    movsd 48(%r13,%r9), %xmm10 /* eps_B */
    
    movsd %xmm4, -112(%rbp)  /* store rho_B */
    movsd %xmm5, -120(%rbp)  /* store u_B */
    movsd %xmm6, -128(%rbp)  /* store v_B */
    movsd %xmm7, -136(%rbp)  /* store w_B */
    movsd %xmm8, -144(%rbp)  /* store p_B */
    movsd %xmm9, -152(%rbp)  /* store gamma_B */
    movsd %xmm10, -160(%rbp) /* store eps_B */
    
    /* Enforce minimums on rho and p */
    movsd -56(%rbp), %xmm0   /* rho_A */
    movsd -16(%rbp), %xmm1   /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)
    
    movsd -112(%rbp), %xmm0  /* rho_B */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -88(%rbp), %xmm0   /* p_A */
    movsd -24(%rbp), %xmm1   /* smallpres */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)
    
    movsd -144(%rbp), %xmm0  /* p_B */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -144(%rbp)
    
    /* Check if densities or pressures are too small (< tiny) */
    movsd -8(%rbp), %xmm0    /* tiny */
    xorpd %xmm1, %xmm1       /* 0.0 */
    
    movsd -56(%rbp), %xmm2   /* rho_A */
    comisd %xmm0, %xmm2
    jbe .L_zero_flux_face
    
    movsd -112(%rbp), %xmm2  /* rho_B */
    comisd %xmm0, %xmm2
    jbe .L_zero_flux_face
    
    movsd -88(%rbp), %xmm2   /* p_A */
    comisd %xmm0, %xmm2
    jbe .L_zero_flux_face
    
    movsd -144(%rbp), %xmm2  /* p_B */
    comisd %xmm0, %xmm2
    jbe .L_zero_flux_face
    
    /* Compute sound speeds: c = sqrt(gamma * p / rho) */
    movsd -88(%rbp), %xmm0   /* p_A */
    movsd -56(%rbp), %xmm1   /* rho_A */
    divsd %xmm1, %xmm0       /* p_A / rho_A */
    movsd -96(%rbp), %xmm1   /* gamma_A */
    mulsd %xmm1, %xmm0       /* gamma_A * p_A / rho_A */
    sqrtsd %xmm0, %xmm0      /* c_A */
    movsd %xmm0, -168(%rbp)  /* store c_A */
    
    movsd -144(%rbp), %xmm0  /* p_B */
    movsd -112(%rbp), %xmm1  /* rho_B */
    divsd %xmm1, %xmm0       /* p_B / rho_B */
    movsd -152(%rbp), %xmm1  /* gamma_B */
    mulsd %xmm1, %xmm0       /* gamma_B * p_B / rho_B */
    sqrtsd %xmm0, %xmm0      /* c_B */
    movsd %xmm0, -176(%rbp)  /* store c_B */
    
    /* Wave speeds: S_L = min(u_A - c_A, u_B - c_B), S_R = max(u_A + c_A, u_B + c_B) */
    movsd -64(%rbp), %xmm0   /* u_A */
    movsd -168(%rbp), %xmm1  /* c_A */
    subsd %xmm1, %xmm0       /* u_A - c_A */
    
    movsd -120(%rbp), %xmm2  /* u_B */
    movsd -176(%rbp), %xmm3  /* c_B */
    subsd %xmm3, %xmm2       /* u_B - c_B */
    
    minsd %xmm2, %xmm0       /* S_L */
    movsd %xmm0, -184(%rbp)  /* store S_L */
    
    movsd -64(%rbp), %xmm0   /* u_A */
    movsd -168(%rbp), %xmm1  /* c_A */
    addsd %xmm1, %xmm0       /* u_A + c_A */
    
    movsd -120(%rbp), %xmm2  /* u_B */
    movsd -176(%rbp), %xmm3  /* c_B */
    addsd %xmm3, %xmm2       /* u_B + c_B */
    
    maxsd %xmm2, %xmm0       /* S_R */
    movsd %xmm0, -192(%rbp)  /* store S_R */
    
    /* Riemann solve */
    movsd -184(%rbp), %xmm0  /* S_L */
    xorpd %xmm1, %xmm1       /* 0.0 */
    comisd %xmm1, %xmm0
    jae .L_use_left_flux     /* if S_L >= 0 */
    
    movsd -192(%rbp), %xmm0  /* S_R */
    comisd %xmm1, %xmm0
    jbe .L_use_right_flux    /* if S_R <= 0 */
    
    /* S_L < 0 and S_R > 0: check hybrid flag */
    cmp $0, %r15
    je .L_hll_flux
    
    /* Hybrid approach: check if shock */
    cmp $0, -48(%rbp)
    je .L_hll_flux
    
    movsd -184(%rbp), %xmm0  /* S_L */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jg .L_use_left_flux
    
    movsd -192(%rbp), %xmm0  /* S_R */
    comisd %xmm1, %xmm0
    jl .L_use_right_flux
    
    jmp .L_hll_flux
    
.L_use_left_flux:
    /* Compute F_L: (rho_A*u_A, rho_A*u_A*u_A + p_A, rho_A*u_A*v_A, rho_A*u_A*w_A, (E_A+p_A)*u_A) */
    movsd -56(%rbp), %xmm0   /* rho_A */
    movsd -64(%rbp), %xmm1   /* u_A */
    mulsd %xmm0, %xmm1       /* rho_A * u_A */
    
    /* flux[0] = rho_A * u_A */
    movsd %xmm1, (%rbx)
    
    /* flux[1] = rho_A * u_A * u_A + p_A */
    movsd %xmm1, %xmm2
    movsd -64(%rbp), %xmm3   /* u_A */
    mulsd %xmm3, %xmm2       /* rho_A * u_A * u_A */
    movsd -88(%rbp), %xmm3   /* p_A */
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx)
    
    /* flux[2] = rho_A * u_A * v_A */
    movsd %xmm1, %xmm2
    movsd -72(%rbp), %xmm3   /* v_A */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    
    /* flux[3] = rho_A * u_A * w_A */
    movsd %xmm1, %xmm2
    movsd -80(%rbp), %xmm3   /* w_A */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    /* flux[4] = (E_A + p_A) * u_A, where E_A = 0.5*rho_A*|u_A|^2 + eps_A */
    movsd -56(%rbp), %xmm0   /* rho_A */
    movsd -64(%rbp), %xmm2   /* u_A */
    movsd %xmm2, %xmm3       /* u_A */
    mulsd %xmm3, %xmm3       /* u_A^2 */
    movsd -72(%rbp), %xmm4   /* v_A */
    movsd %xmm4, %xmm5       /* v_A */
    mulsd %xmm5, %xmm5       /* v_A^2 */
    addsd %xmm5, %xmm3       /* u_A^2 + v_A^2 */
    movsd -80(%rbp), %xmm4   /* w_A */
    movsd %xmm4, %xmm5       /* w_A */
    mulsd %xmm5, %xmm5       /* w_A^2 */
    addsd %xmm5, %xmm3       /* u_A^2 + v_A^2 + w_A^2 */
    mulsd %xmm11, %xmm3      /* 0.5 * (u_A^2 + v_A^2 + w_A^2) */
    mulsd %xmm0, %xmm3       /* rho_A * 0.5 * |u_A|^2 */
    movsd -104(%rbp), %xmm4  /* eps_A */
    addsd %xmm4, %xmm3       /* E_A */
    movsd -88(%rbp), %xmm4   /* p_A */
    addsd %xmm4, %xmm3       /* E_A + p_A */
    movsd -64(%rbp), %xmm4   /* u_A */
    mulsd %xmm4, %xmm3       /* (E_A + p_A) * u_A */
    movsd %xmm3, 32(%rbx)
    
    jmp .L_add_viscosity
    
.L_use_right_flux:
    /* Compute F_R: (rho_B*u_B, rho_B*u_B*u_B + p_B, rho_B*u_B*v_B, rho_B*u_B*w_B, (E_B+p_B)*u_B) */
    movsd -112(%rbp), %xmm0  /* rho_B */
    movsd -120(%rbp), %xmm1  /* u_B */
    mulsd %xmm0, %xmm1       /* rho_B * u_B */
    
    movsd %xmm1, (%rbx)
    
    movsd %xmm1, %xmm2
    movsd -120(%rbp), %xmm3  /* u_B */
    mulsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3  /* p_B */
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx)
    
    movsd %xmm1, %xmm2
    movsd -128(%rbp), %xmm3  /* v_B */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    
    movsd %xmm1, %xmm2
    movsd -136(%rbp), %xmm3  /* w_B */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    movsd -112(%rbp), %xmm0  /* rho_B */
    movsd -120(%rbp), %xmm2  /* u_B */
    movsd %xmm2, %xmm3       /* u_B */
    mulsd %xmm3, %xmm3       /* u_B^2 */
    movsd -128(%rbp), %xmm4  /* v_B */
    movsd %xmm4, %xmm5       /* v_B */
    mulsd %xmm5, %xmm5       /* v_B^2 */
    addsd %xmm5, %xmm3       /* u_B^2 + v_B^2 */
    movsd -136(%rbp), %xmm4  /* w_B */
    movsd %xmm4, %xmm5       /* w_B */
    mulsd %xmm5, %xmm5       /* w_B^2 */
    addsd %xmm5, %xmm3       /* u_B^2 + v_B^2 + w_B^2 */
    mulsd %xmm11, %xmm3      /* 0.5 * |u_B|^2 */
    mulsd %xmm0, %xmm3       /* rho_B * 0.5 * |u_B|^2 */
    movsd -160(%rbp), %xmm4  /* eps_B */
    addsd %xmm4, %xmm3       /* E_B */
    movsd -144(%rbp), %xmm4  /* p_B */
    addsd %xmm4, %xmm3       /* E_B + p_B */
    movsd -120(%rbp), %xmm4  /* u_B */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 32(%rbx)
    
    jmp .L_add_viscosity
    
.L_zero_flux_face:
    /* Set flux to zero */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    
    jmp .L_add_viscosity
    
.L_hll_flux:
    /* HLL flux */
    movsd -184(%rbp), %xmm0  /* S_L */
    movsd -192(%rbp), %xmm1  /* S_R */
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jl .L_hll_left_neg
    
    /* S_L >= 0: use left flux */
    movsd -56(%rbp), %xmm0   /* rho_A */
    movsd -64(%rbp), %xmm1   /* u_A */
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)
    movsd %xmm1, %xmm2
    movsd -64(%rbp), %xmm3   /* u_A */
    mulsd %xmm3, %xmm2
    movsd -88(%rbp), %xmm3   /* p_A */
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx)
    movsd %xmm1, %xmm2
    movsd -72(%rbp), %xmm3   /* v_A */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    movsd %xmm1, %xmm2
    movsd -80(%rbp), %xmm3   /* w_A */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    movsd -56(%rbp), %xmm0   /* rho_A */
    movsd -64(%rbp), %xmm2   /* u_A */
    movsd %xmm2, %xmm3       /* u_A */
    mulsd %xmm3, %xmm3       /* u_A^2 */
    movsd -72(%rbp), %xmm4   /* v_A */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* v_A^2 */
    addsd %xmm5, %xmm3
    movsd -80(%rbp), %xmm4   /* w_A */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* w_A^2 */
    addsd %xmm5, %xmm3
    mulsd %xmm11, %xmm3      /* 0.5 * |u_A|^2 */
    mulsd %xmm0, %xmm3
    movsd -104(%rbp), %xmm4  /* eps_A */
    addsd %xmm4, %xmm3
    movsd -88(%rbp), %xmm4   /* p_A */
    addsd %xmm4, %xmm3
    movsd -64(%rbp), %xmm4   /* u_A */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 32(%rbx)
    
    jmp .L_add_viscosity
    
.L_hll_left_neg:
    movsd -192(%rbp), %xmm0  /* S_R */
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jg .L_hll_right_pos
    
    /* S_R <= 0: use right flux */
    movsd -112(%rbp), %xmm0  /* rho_B */
    movsd -120(%rbp), %xmm1  /* u_B */
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)
    movsd %xmm1, %xmm2
    movsd -120(%rbp), %xmm3  /* u_B */
    mulsd %xmm3, %xmm2
    movsd -144(%rbp), %xmm3  /* p_B */
    addsd %xmm3, %xmm2
    movsd %xmm2, 8(%rbx)
    movsd %xmm1, %xmm2
    movsd -128(%rbp), %xmm3  /* v_B */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    movsd %xmm1, %xmm2
    movsd -136(%rbp), %xmm3  /* w_B */
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    movsd -112(%rbp), %xmm0  /* rho_B */
    movsd -120(%rbp), %xmm2  /* u_B */
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3
    movsd -128(%rbp), %xmm4  /* v_B */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm3
    movsd -136(%rbp), %xmm4  /* w_B */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm3
    mulsd %xmm11, %xmm3
    mulsd %xmm0, %xmm3
    movsd -160(%rbp), %xmm4  /* eps_B */
    addsd %xmm4, %xmm3
    movsd -144(%rbp), %xmm4  /* p_B */
    addsd %xmm4, %xmm3
    movsd -120(%rbp), %xmm4  /* u_B */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 32(%rbx)
    
    jmp .L_add_viscosity
    
.L_hll_right_pos:
    /* S_L < 0 and S_R > 0: HLL average */
    movsd -184(%rbp), %xmm0  /* S_L */
    movsd -192(%rbp), %xmm1  /* S_R */
    
    /* Compute HLL flux = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    /* Start with left flux in temp storage */
    movsd -56(%rbp), %xmm2   /* rho_A */
    movsd -64(%rbp), %xmm3   /* u_A */
    mulsd %xmm2, %xmm3       /* rho_A * u_A = F_L[0] */
    
    movsd -112(%rbp), %xmm4  /* rho_B */
    movsd -120(%rbp), %xmm5  /* u_B */
    mulsd %xmm4, %xmm5       /* rho_B * u_B = F_R[0] */
    
    mulsd %xmm1, %xmm3       /* S_R * F_L[0] */
    mulsd %xmm0, %xmm5       /* S_L * F_R[0] */
    subsd %xmm5, %xmm3       /* S_R * F_L[0] - S_L * F_R[0] */
    
    /* Add S_R * S_L * (U_R[0] - U_L[0]) = S_R * S_L * (rho_B - rho_A) */
    mulsd %xmm0, %xmm1       /* S_R * S_L */
    movsd -112(%rbp), %xmm6  /* rho_B */
    movsd -56(%rbp), %xmm7   /* rho_A */
    subsd %xmm7, %xmm6       /* rho_B - rho_A */
    mulsd %xmm1, %xmm6       /* S_R * S_L * (rho_B - rho_A) */
    addsd %xmm6, %xmm3       /* F[0] numerator */
    
    /* Divide by S_R - S_L */
    movsd -192(%rbp), %xmm5  /* S_R */
    movsd -184(%rbp), %xmm6  /* S_L */
    subsd %xmm6, %xmm5       /* S_R - S_L */
    divsd %xmm5, %xmm3       /* HLL[0] */
    movsd %xmm3, (%rbx)
    
    /* Simplification for energy flux */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    
.L_add_viscosity:
    /* Add artificial viscosity term: nu = cvisc * max(u_A - u_B, 0) */
    movsd -32(%rbp), %xmm0   /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .L_next_face          /* if cvisc == 0, skip */
    
    movsd -64(%rbp), %xmm1   /* u_A */
    movsd -120(%rbp), %xmm2  /* u_B */
    subsd %xmm2, %xmm1       /* u_A - u_B */
    
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1       /* max(u_A - u_B, 0) */
    mulsd %xmm0, %xmm1       /* nu = cvisc * max(...) */
    movsd %xmm1, -200(%rbp)  /* store nu */
    
    /* Add nu * (W_A - W_B) to flux */
    /* W = (rho, rho*u, rho*v, rho*w, E_v) */
    
    movsd -200(%rbp), %xmm0  /* nu */
    movsd -56(%rbp), %xmm1   /* rho_A */
    movsd -112(%rbp), %xmm2  /* rho_B */
    subsd %xmm2, %xmm1       /* rho_A - rho_B */
    mulsd %xmm0, %xmm1
    addsd (%rbx), %xmm1
    movsd %xmm1, (%rbx)
    
    movsd -200(%rbp), %xmm0  /* nu */
    movsd -56(%rbp), %xmm1   /* rho_A */
    movsd -64(%rbp), %xmm2   /* u_A */
    mulsd %xmm1, %xmm2       /* rho_A * u_A */
    
    movsd -112(%rbp), %xmm3  /* rho_B */
    movsd -120(%rbp), %xmm4  /* u_B */
    mulsd %xmm3, %xmm4       /* rho_B * u_B */
    
    subsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    addsd 8(%rbx), %xmm2
    movsd %xmm2, 8(%rbx)
    
    movsd -200(%rbp), %xmm0  /* nu */
    movsd -56(%rbp), %xmm1   /* rho_A */
    movsd -72(%rbp), %xmm2   /* v_A */
    mulsd %xmm1, %xmm2       /* rho_A * v_A */
    
    movsd -112(%rbp), %xmm3  /* rho_B */
    movsd -128(%rbp), %xmm4  /* v_B */
    mulsd %xmm3, %xmm4       /* rho_B * v_B */
    
    subsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    addsd 16(%rbx), %xmm2
    movsd %xmm2, 16(%rbx)
    
    movsd -200(%rbp), %xmm0  /* nu */
    movsd -56(%rbp), %xmm1   /* rho_A */
    movsd -80(%rbp), %xmm2   /* w_A */
    mulsd %xmm1, %xmm2       /* rho_A * w_A */
    
    movsd -112(%rbp), %xmm3  /* rho_B */
    movsd -136(%rbp), %xmm4  /* w_B */
    mulsd %xmm3, %xmm4       /* rho_B * w_B */
    
    subsd %xmm4, %xmm2
    mulsd %xmm0, %xmm2
    addsd 24(%rbx), %xmm2
    movsd %xmm2, 24(%rbx)
    
    /* Energy component: E_v = 0.5*rho*|u|^2 + eps */
    movsd -200(%rbp), %xmm0  /* nu */
    
    movsd -56(%rbp), %xmm1   /* rho_A */
    movsd -64(%rbp), %xmm2   /* u_A */
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3       /* u_A^2 */
    movsd -72(%rbp), %xmm4   /* v_A */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* v_A^2 */
    addsd %xmm5, %xmm3
    movsd -80(%rbp), %xmm4   /* w_A */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* w_A^2 */
    addsd %xmm5, %xmm3       /* |u_A|^2 */
    mulsd %xmm11, %xmm3      /* 0.5 * |u_A|^2 */
    mulsd %xmm1, %xmm3       /* 0.5 * rho_A * |u_A|^2 */
    movsd -104(%rbp), %xmm4  /* eps_A */
    addsd %xmm4, %xmm3       /* E_v_A */
    
    movsd -112(%rbp), %xmm4  /* rho_B */
    movsd -120(%rbp), %xmm5  /* u_B */
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6       /* u_B^2 */
    movsd -128(%rbp), %xmm7  /* v_B */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8       /* v_B^2 */
    addsd %xmm8, %xmm6
    movsd -136(%rbp), %xmm7  /* w_B */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8       /* w_B^2 */
    addsd %xmm8, %xmm6       /* |u_B|^2 */
    mulsd %xmm11, %xmm6      /* 0.5 * |u_B|^2 */
    mulsd %xmm4, %xmm6       /* 0.5 * rho_B * |u_B|^2 */
    movsd -160(%rbp), %xmm7  /* eps_B */
    addsd %xmm7, %xmm6       /* E_v_B */
    
    subsd %xmm6, %xmm3       /* E_v_A - E_v_B */
    mulsd %xmm0, %xmm3
    addsd 32(%rbx), %xmm3
    movsd %xmm3, 32(%rbx)
    
.L_next_face:
    /* Move to next face */
    add $40, %rbx            /* rbx += 5*8 (5 flux components) */
    inc %r10                 /* f++ */
    jmp .L_face_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $256, %rsp
    pop %rbp
    ret

.section .rodata
.L_half:
    .double 0.5
