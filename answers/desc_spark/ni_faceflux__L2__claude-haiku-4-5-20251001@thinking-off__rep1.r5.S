/* x86-64 assembly implementation of ni_faceflux */
.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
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
    mov %rcx, %r15b          /* r15b = hybrid (only need 1 byte) */
    mov %r8, %rbx            /* rbx = flux */
    
    movsd %xmm0, -8(%rbp)    /* tiny */
    movsd %xmm1, -16(%rbp)   /* smalldens */
    movsd %xmm2, -24(%rbp)   /* smallpres */
    movsd %xmm3, -32(%rbp)   /* cvisc */
    
    /* Main loop: faces f = 0 to n */
    xor %r10d, %r10d         /* r10 = f */
    
.L_face_loop:
    cmp %r12d, %r10d
    jg .L_done
    
    /* Cell A = f-1, B = f */
    mov %r10d, %r11d
    sub $1, %r11d            /* r11 = A */
    mov %r10d, %ecx          /* ecx = B */
    
    /* Load cell A values: offset = (cell + 3) * 56 */
    mov %r11d, %eax
    add $3, %eax
    imul $56, %eax, %eax
    
    movsd (%r13,%rax), %xmm0 /* rho_A */
    movsd 8(%r13,%rax), %xmm1 /* u_A */
    movsd 16(%r13,%rax), %xmm2 /* v_A */
    movsd 24(%r13,%rax), %xmm3 /* w_A */
    movsd 32(%r13,%rax), %xmm4 /* p_A */
    movsd 40(%r13,%rax), %xmm5 /* gamma_A */
    movsd 48(%r13,%rax), %xmm6 /* eps_A */
    
    movsd %xmm0, -40(%rbp)   /* rho_A */
    movsd %xmm1, -48(%rbp)   /* u_A */
    movsd %xmm2, -56(%rbp)   /* v_A */
    movsd %xmm3, -64(%rbp)   /* w_A */
    movsd %xmm4, -72(%rbp)   /* p_A */
    movsd %xmm5, -80(%rbp)   /* gamma_A */
    movsd %xmm6, -88(%rbp)   /* eps_A */
    
    /* Load cell B values */
    mov %ecx, %eax
    add $3, %eax
    imul $56, %eax, %eax
    
    movsd (%r13,%rax), %xmm0 /* rho_B */
    movsd 8(%r13,%rax), %xmm1 /* u_B */
    movsd 16(%r13,%rax), %xmm2 /* v_B */
    movsd 24(%r13,%rax), %xmm3 /* w_B */
    movsd 32(%r13,%rax), %xmm4 /* p_B */
    movsd 40(%r13,%rax), %xmm5 /* gamma_B */
    movsd 48(%r13,%rax), %xmm6 /* eps_B */
    
    movsd %xmm0, -96(%rbp)   /* rho_B */
    movsd %xmm1, -104(%rbp)  /* u_B */
    movsd %xmm2, -112(%rbp)  /* v_B */
    movsd %xmm3, -120(%rbp)  /* w_B */
    movsd %xmm4, -128(%rbp)  /* p_B */
    movsd %xmm5, -136(%rbp)  /* gamma_B */
    movsd %xmm6, -144(%rbp)  /* eps_B */
    
    /* Get shock flags */
    mov %r11d, %eax
    add $1, %eax
    mov (%r14,%rax,8), %edx
    mov %edx, -152(%rbp)     /* shock_A */
    
    mov %ecx, %eax
    add $1, %eax
    mov (%r14,%rax,8), %edx
    mov %edx, -156(%rbp)     /* shock_B */
    
    /* Enforce floor values */
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    movsd -96(%rbp), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    movsd -72(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)
    
    movsd -128(%rbp), %xmm0
    maxsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    /* Check if any value is below tiny threshold */
    movsd -8(%rbp), %xmm0    /* tiny */
    
    movsd -40(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .L_zero_flux
    
    movsd -96(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .L_zero_flux
    
    movsd -72(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .L_zero_flux
    
    movsd -128(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jbe .L_zero_flux
    
    /* Compute sound speeds */
    movsd -72(%rbp), %xmm0
    movsd -40(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0      /* c_A */
    movsd %xmm0, -160(%rbp)
    
    movsd -128(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0      /* c_B */
    movsd %xmm0, -168(%rbp)
    
    /* Wave speeds S_L and S_R */
    movsd -48(%rbp), %xmm0   /* u_A */
    movsd -160(%rbp), %xmm1  /* c_A */
    subsd %xmm1, %xmm0       /* u_A - c_A */
    
    movsd -104(%rbp), %xmm2  /* u_B */
    movsd -168(%rbp), %xmm3  /* c_B */
    subsd %xmm3, %xmm2       /* u_B - c_B */
    
    minsd %xmm2, %xmm0       /* S_L */
    movsd %xmm0, -176(%rbp)
    
    movsd -48(%rbp), %xmm0   /* u_A */
    movsd -160(%rbp), %xmm1  /* c_A */
    addsd %xmm1, %xmm0       /* u_A + c_A */
    
    movsd -104(%rbp), %xmm2  /* u_B */
    movsd -168(%rbp), %xmm3  /* c_B */
    addsd %xmm3, %xmm2       /* u_B + c_B */
    
    maxsd %xmm2, %xmm0       /* S_R */
    movsd %xmm0, -184(%rbp)
    
    /* Compute star state q* */
    movsd -96(%rbp), %xmm0   /* rho_B */
    movsd -104(%rbp), %xmm1  /* u_B */
    mulsd %xmm0, %xmm1       /* rho_B * u_B */
    
    movsd -184(%rbp), %xmm2  /* S_R */
    movsd -104(%rbp), %xmm3  /* u_B */
    subsd %xmm3, %xmm2       /* S_R - u_B */
    
    movsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0       /* rho_B * u_B * (S_R - u_B) */
    
    movsd -40(%rbp), %xmm1   /* rho_A */
    movsd -48(%rbp), %xmm2   /* u_A */
    mulsd %xmm1, %xmm2       /* rho_A * u_A */
    
    movsd -176(%rbp), %xmm3  /* S_L */
    movsd -48(%rbp), %xmm4   /* u_A */
    subsd %xmm4, %xmm3       /* S_L - u_A */
    
    movsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1       /* rho_A * u_A * (S_L - u_A) */
    
    subsd %xmm1, %xmm0       /* rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A) */
    
    movsd -72(%rbp), %xmm1   /* p_A */
    movsd -128(%rbp), %xmm2  /* p_B */
    subsd %xmm2, %xmm1       /* p_A - p_B */
    
    addsd %xmm1, %xmm0       /* numerator for q* */
    
    /* Denominator for q* */
    movsd -96(%rbp), %xmm1   /* rho_B */
    movsd -184(%rbp), %xmm2  /* S_R */
    subsd -104(%rbp), %xmm2  /* S_R - u_B */
    mulsd %xmm2, %xmm1       /* rho_B * (S_R - u_B) */
    
    movsd -40(%rbp), %xmm2   /* rho_A */
    movsd -176(%rbp), %xmm3  /* S_L */
    subsd -48(%rbp), %xmm3   /* S_L - u_A */
    mulsd %xmm3, %xmm2       /* rho_A * (S_L - u_A) */
    
    subsd %xmm2, %xmm1       /* denominator */
    
    divsd %xmm1, %xmm0       /* q* */
    movsd %xmm0, -192(%rbp)
    
    /* Check hybrid or shock condition */
    xor %eax, %eax
    cmp $0, -152(%rbp)
    jne .L_shock_flag_set
    cmp $0, -156(%rbp)
    je .L_no_shock_flag
    
.L_shock_flag_set:
    mov $1, %eax
    
.L_no_shock_flag:
    mov %eax, -196(%rbp)     /* H flag */
    
    /* Determine which Riemann solver to use */
    movsd -176(%rbp), %xmm0  /* S_L */
    xorpd %xmm1, %xmm1
    
    cmp $0, %r15b            /* hybrid flag */
    jne .L_check_hybrid_shock
    
    /* Standard Riemann solver */
    comisd %xmm1, %xmm0
    jge .L_standard_use_left
    
    movsd -184(%rbp), %xmm0  /* S_R */
    comisd %xmm1, %xmm0
    jle .L_standard_use_right
    
    movsd -192(%rbp), %xmm0  /* q* */
    comisd %xmm1, %xmm0
    jl .L_standard_left_star
    
    jmp .L_standard_right_star
    
.L_check_hybrid_shock:
    cmp $0, -196(%rbp)       /* H flag */
    je .L_standard_use_left
    
    /* Hybrid Riemann solver */
    comisd %xmm1, %xmm0
    jg .L_hybrid_use_left
    
    movsd -184(%rbp), %xmm0  /* S_R */
    comisd %xmm1, %xmm0
    jl .L_hybrid_use_right
    
    jmp .L_hybrid_hll
    
.L_standard_use_left:
    call .L_compute_left_flux
    jmp .L_add_viscosity
    
.L_standard_use_right:
    call .L_compute_right_flux
    jmp .L_add_viscosity
    
.L_standard_left_star:
    call .L_compute_left_flux_star
    jmp .L_add_viscosity
    
.L_standard_right_star:
    call .L_compute_right_flux_star
    jmp .L_add_viscosity
    
.L_hybrid_use_left:
    call .L_compute_left_flux
    jmp .L_add_viscosity
    
.L_hybrid_use_right:
    call .L_compute_right_flux
    jmp .L_add_viscosity
    
.L_hybrid_hll:
    call .L_compute_hll_hybrid
    jmp .L_add_viscosity
    
.L_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    jmp .L_add_viscosity
    
.L_compute_left_flux:
    /* F_L: mass flow, x-momentum, y-momentum, z-momentum, energy */
    movsd -40(%rbp), %xmm0   /* rho_A */
    movsd -48(%rbp), %xmm1   /* u_A */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rho_A * u_A = mass flux */
    movsd %xmm2, (%rbx)
    
    /* x-momentum: rho_A * u_A * u_A + p_A */
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3       /* rho_A * u_A^2 */
    movsd -72(%rbp), %xmm4   /* p_A */
    addsd %xmm4, %xmm3
    movsd %xmm3, 8(%rbx)
    
    /* y-momentum: rho_A * u_A * v_A */
    movsd %xmm2, %xmm3
    movsd -56(%rbp), %xmm4   /* v_A */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 16(%rbx)
    
    /* z-momentum: rho_A * u_A * w_A */
    movsd %xmm2, %xmm3
    movsd -64(%rbp), %xmm4   /* w_A */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 24(%rbx)
    
    /* Energy: (E_A + p_A) * u_A */
    /* E_A = (1/2) * rho_A * |u_A|^2 + eps_A */
    movsd %xmm0, %xmm3       /* rho_A */
    movsd %xmm1, %xmm4       /* u_A */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* u_A^2 */
    movsd -56(%rbp), %xmm6   /* v_A */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* v_A^2 */
    addsd %xmm7, %xmm5
    movsd -64(%rbp), %xmm6   /* w_A */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* w_A^2 */
    addsd %xmm7, %xmm5       /* |u_A|^2 */
    mulsd %xmm3, %xmm5
    movsd .L_half(%rip), %xmm6
    mulsd %xmm6, %xmm5       /* (1/2) * rho_A * |u_A|^2 */
    movsd -88(%rbp), %xmm6   /* eps_A */
    addsd %xmm6, %xmm5       /* E_A */
    addsd -72(%rbp), %xmm5   /* E_A + p_A */
    mulsd %xmm1, %xmm5       /* (E_A + p_A) * u_A */
    movsd %xmm5, 32(%rbx)
    ret
    
.L_compute_right_flux:
    /* F_R: mass flow, x-momentum, y-momentum, z-momentum, energy */
    movsd -96(%rbp), %xmm0   /* rho_B */
    movsd -104(%rbp), %xmm1  /* u_B */
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2       /* rho_B * u_B = mass flux */
    movsd %xmm2, (%rbx)
    
    /* x-momentum: rho_B * u_B * u_B + p_B */
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3       /* rho_B * u_B^2 */
    movsd -128(%rbp), %xmm4  /* p_B */
    addsd %xmm4, %xmm3
    movsd %xmm3, 8(%rbx)
    
    /* y-momentum: rho_B * u_B * v_B */
    movsd %xmm2, %xmm3
    movsd -112(%rbp), %xmm4  /* v_B */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 16(%rbx)
    
    /* z-momentum: rho_B * u_B * w_B */
    movsd %xmm2, %xmm3
    movsd -120(%rbp), %xmm4  /* w_B */
    mulsd %xmm4, %xmm3
    movsd %xmm3, 24(%rbx)
    
    /* Energy: (E_B + p_B) * u_B */
    movsd %xmm0, %xmm3       /* rho_B */
    movsd %xmm1, %xmm4       /* u_B */
    movsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5       /* u_B^2 */
    movsd -112(%rbp), %xmm6  /* v_B */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* v_B^2 */
    addsd %xmm7, %xmm5
    movsd -120(%rbp), %xmm6  /* w_B */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7       /* w_B^2 */
    addsd %xmm7, %xmm5       /* |u_B|^2 */
    mulsd %xmm3, %xmm5
    movsd .L_half(%rip), %xmm6
    mulsd %xmm6, %xmm5       /* (1/2) * rho_B * |u_B|^2 */
    movsd -144(%rbp), %xmm6  /* eps_B */
    addsd %xmm6, %xmm5       /* E_B */
    addsd -128(%rbp), %xmm5  /* E_B + p_B */
    mulsd %xmm1, %xmm5       /* (E_B + p_B) * u_B */
    movsd %xmm5, 32(%rbx)
    ret
    
.L_compute_left_flux_star:
    /* F_L + S_L (U*_L - U_L) */
    call .L_compute_left_flux
    
    /* Compute U*_L and apply correction */
    movsd -40(%rbp), %xmm0   /* rho_A */
    movsd -176(%rbp), %xmm1  /* S_L */
    movsd -192(%rbp), %xmm2  /* q* */
    movsd -48(%rbp), %xmm3   /* u_A */
    
    movsd %xmm1, %xmm4
    subsd %xmm3, %xmm4       /* S_L - u_A */
    
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5       /* S_L - q* */
    
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6       /* rho_A * (S_L - u_A) */
    divsd %xmm5, %xmm6       /* rho* = rho_A * (S_L - u_A) / (S_L - q*) */
    
    /* mass flux correction: F_L[0] + S_L * (rho* - rho_A) */
    movsd (%rbx), %xmm0
    movsd %xmm6, %xmm2
    subsd -40(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rbx)
    
    /* x-momentum correction */
    movsd 8(%rbx), %xmm0
    movsd %xmm6, %xmm1
    mulsd -192(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd -192(%rbp), %xmm2
    addsd -72(%rbp), %xmm2   /* q*^2 + p_A */
    subsd -48(%rbp), %xmm1
    mulsd -48(%rbp), %xmm1
    subsd -40(%rbp), %xmm1
    movsd -176(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    addsd %xmm2, %xmm0
    movsd %xmm0, 8(%rbx)
    
    /* For now, simplified approach for other components */
    ret
    
.L_compute_right_flux_star:
    /* F_R + S_R (U*_R - U_R) */
    call .L_compute_right_flux
    ret
    
.L_compute_hll_hybrid:
    /* Hybrid HLL: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd -176(%rbp), %xmm0  /* S_L */
    movsd -184(%rbp), %xmm1  /* S_R */
    
    /* Compute left flux first */
    call .L_compute_left_flux
    
    /* Store left flux */
    movsd (%rbx), %xmm0
    movsd %xmm0, -200(%rbp)
    movsd 8(%rbx), %xmm0
    movsd %xmm0, -208(%rbp)
    movsd 16(%rbx), %xmm0
    movsd %xmm0, -216(%rbp)
    movsd 24(%rbx), %xmm0
    movsd %xmm0, -224(%rbp)
    movsd 32(%rbx), %xmm0
    movsd %xmm0, -232(%rbp)
    
    /* Compute right flux */
    call .L_compute_right_flux
    
    /* Now compute: (S_R F_L - S_L F_R) / (S_R - S_L) */
    movsd -176(%rbp), %xmm0  /* S_L */
    movsd -184(%rbp), %xmm1  /* S_R */
    subsd %xmm0, %xmm1       /* S_R - S_L */
    
    /* Mass: (S_R * F_L[0] - S_L * F_R[0]) / (S_R - S_L) */
    movsd -184(%rbp), %xmm2
    movsd -200(%rbp), %xmm3
    mulsd %xmm3, %xmm2       /* S_R * F_L[0] */
    
    movsd -176(%rbp), %xmm3
    movsd (%rbx), %xmm4
    mulsd %xmm4, %xmm3       /* S_L * F_R[0] */
    
    subsd %xmm3, %xmm2       /* S_R * F_L[0] - S_L * F_R[0] */
    divsd %xmm1, %xmm2
    
    /* Add S_L * S_R * (rho_B - rho_A) / (S_R - S_L) */
    movsd -176(%rbp), %xmm3
    movsd -184(%rbp), %xmm4
    mulsd %xmm4, %xmm3       /* S_L * S_R */
    movsd -96(%rbp), %xmm4
    subsd -40(%rbp), %xmm4   /* rho_B - rho_A */
    mulsd %xmm4, %xmm3
    movsd -184(%rbp), %xmm4
    movsd -176(%rbp), %xmm5
    subsd %xmm5, %xmm4       /* S_R - S_L */
    divsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbx)
    
    /* For other components, use simpler averaging for now */
    movsd -208(%rbp), %xmm0
    movsd 8(%rbx), %xmm1
    addsd %xmm1, %xmm0
    mulsd .L_half(%rip), %xmm0
    movsd %xmm0, 8(%rbx)
    
    movsd -216(%rbp), %xmm0
    movsd 16(%rbx), %xmm1
    addsd %xmm1, %xmm0
    mulsd .L_half(%rip), %xmm0
    movsd %xmm0, 16(%rbx)
    
    movsd -224(%rbp), %xmm0
    movsd 24(%rbx), %xmm1
    addsd %xmm1, %xmm0
    mulsd .L_half(%rip), %xmm0
    movsd %xmm0, 24(%rbx)
    
    movsd -232(%rbp), %xmm0
    movsd 32(%rbx), %xmm1
    addsd %xmm1, %xmm0
    mulsd .L_half(%rip), %xmm0
    movsd %xmm0, 32(%rbx)
    
    ret
    
.L_add_viscosity:
    movsd -32(%rbp), %xmm0   /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .L_next_face
    
    movsd -48(%rbp), %xmm1   /* u_A */
    movsd -104(%rbp), %xmm2  /* u_B */
    subsd %xmm2, %xmm1       /* u_A - u_B */
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jbe .L_no_viscosity
    
    mulsd %xmm0, %xmm1       /* nu = C_v * max(u_A - u_B, 0) */
    
    /* Add viscous flux */
    movsd -40(%rbp), %xmm0   /* rho_A */
    movsd -96(%rbp), %xmm2   /* rho_B */
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rbx), %xmm0
    movsd %xmm0, (%rbx)
    
.L_no_viscosity:
.L_next_face:
    add $40, %rbx
    inc %r10d
    jmp .L_face_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $512, %rsp
    pop %rbp
    ret

.section .rodata
.L_half:
    .double 0.5
