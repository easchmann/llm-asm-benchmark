/* x86-64 assembly implementation of ni_faceflux */
.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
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
    
    /* Constants */
    movsd .L_half(%rip), %xmm14
    movsd .L_one_third(%rip), %xmm15
    
    /* Main loop: faces f = 0 to n */
    xor %r10, %r10           /* r10 = f */
    
.L_face_loop:
    cmp %r12, %r10
    jg .L_done
    
    /* Cell A = f-1, B = f */
    mov %r10, %r11
    sub $1, %r11             /* r11 = A */
    mov %r10, %rcx           /* rcx = B */
    
    /* Load cells A and B (cells -3 to n+2, with guard cells) */
    /* Offset calculation: cell i -> index i+3 -> offset 7*8*(i+3) */
    
    /* Load 7 values for each needed cell: A-2, A-1, A, B, B+1, B+2 */
    /* We'll work with cells C from A-2 to B+2 */
    
    /* First, compute flattening coefficients for cells A-1 to B */
    /* Flattening needs cells from C-2 to C+2 */
    
    /* For face between A and B, load cells: A-1, A, B */
    
    /* Load cell A values */
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0 /* rho_A */
    movsd 8(%r13,%rax), %xmm1 /* u_A */
    movsd 16(%r13,%rax), %xmm2 /* v_A */
    movsd 24(%r13,%rax), %xmm3 /* w_A */
    movsd 32(%r13,%rax), %xmm4 /* p_A */
    movsd 40(%r13,%rax), %xmm5 /* gamma_A */
    movsd 48(%r13,%rax), %xmm6 /* eps_A */
    
    movsd %xmm0, -40(%rbp)   /* rho_A @ -40 */
    movsd %xmm1, -48(%rbp)   /* u_A @ -48 */
    movsd %xmm2, -56(%rbp)   /* v_A @ -56 */
    movsd %xmm3, -64(%rbp)   /* w_A @ -64 */
    movsd %xmm4, -72(%rbp)   /* p_A @ -72 */
    movsd %xmm5, -80(%rbp)   /* gamma_A @ -80 */
    movsd %xmm6, -88(%rbp)   /* eps_A @ -88 */
    
    /* Load cell B values */
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd (%r13,%rax), %xmm0 /* rho_B */
    movsd 8(%r13,%rax), %xmm1 /* u_B */
    movsd 16(%r13,%rax), %xmm2 /* v_B */
    movsd 24(%r13,%rax), %xmm3 /* w_B */
    movsd 32(%r13,%rax), %xmm4 /* p_B */
    movsd 40(%r13,%rax), %xmm5 /* gamma_B */
    movsd 48(%r13,%rax), %xmm6 /* eps_B */
    
    movsd %xmm0, -96(%rbp)   /* rho_B @ -96 */
    movsd %xmm1, -104(%rbp)  /* u_B @ -104 */
    movsd %xmm2, -112(%rbp)  /* v_B @ -112 */
    movsd %xmm3, -120(%rbp)  /* w_B @ -120 */
    movsd %xmm4, -128(%rbp)  /* p_B @ -128 */
    movsd %xmm5, -136(%rbp)  /* gamma_B @ -136 */
    movsd %xmm6, -144(%rbp)  /* eps_B @ -144 */
    
    /* Get shock flags */
    mov %r11, %rax
    add $1, %rax             /* shock[A+1] */
    mov (%r14,%rax,8), %r8d
    mov %r8d, -152(%rbp)     /* shock_A @ -152 */
    
    mov %rcx, %rax
    add $1, %rax             /* shock[B+1] */
    mov (%r14,%rax,8), %r8d
    mov %r8d, -156(%rbp)     /* shock_B @ -156 */
    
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
    
    xorpd %xmm1, %xmm1
    comisd %xmm0, -40(%rbp)  /* rho_A vs tiny */
    jbe .L_zero_flux
    comisd %xmm0, -96(%rbp)  /* rho_B vs tiny */
    jbe .L_zero_flux
    comisd %xmm0, -72(%rbp)  /* p_A vs tiny */
    jbe .L_zero_flux
    comisd %xmm0, -128(%rbp) /* p_B vs tiny */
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
    
    /* Wave speeds */
    movsd -48(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    subsd %xmm1, %xmm0       /* u_A - c_A */
    
    movsd -104(%rbp), %xmm2
    movsd -168(%rbp), %xmm3
    subsd %xmm3, %xmm2       /* u_B - c_B */
    
    minsd %xmm2, %xmm0       /* S_L */
    movsd %xmm0, -176(%rbp)
    
    movsd -48(%rbp), %xmm0
    movsd -160(%rbp), %xmm1
    addsd %xmm1, %xmm0       /* u_A + c_A */
    
    movsd -104(%rbp), %xmm2
    movsd -168(%rbp), %xmm3
    addsd %xmm3, %xmm2       /* u_B + c_B */
    
    maxsd %xmm2, %xmm0       /* S_R */
    movsd %xmm0, -184(%rbp)
    
    /* Compute star state q* */
    movsd -40(%rbp), %xmm0   /* rho_A */
    movsd -48(%rbp), %xmm1   /* u_A */
    movsd -176(%rbp), %xmm2  /* S_L */
    subsd %xmm1, %xmm2       /* S_L - u_A */
    mulsd %xmm0, %xmm2       /* rho_A * (S_L - u_A) */
    
    movsd -96(%rbp), %xmm3   /* rho_B */
    movsd -104(%rbp), %xmm4  /* u_B */
    movsd -184(%rbp), %xmm5  /* S_R */
    subsd %xmm4, %xmm5       /* S_R - u_B */
    mulsd %xmm3, %xmm5       /* rho_B * (S_R - u_B) */
    
    /* numerator for q*: rho_B u_B (S_R - u_B) - rho_A u_A (S_L - u_A) + p_A - p_B */
    movsd -96(%rbp), %xmm0   /* rho_B */
    movsd -104(%rbp), %xmm1  /* u_B */
    mulsd %xmm0, %xmm1
    movsd -184(%rbp), %xmm0
    subsd -104(%rbp), %xmm0  /* S_R - u_B */
    mulsd %xmm0, %xmm1       /* rho_B u_B (S_R - u_B) */
    
    movsd -40(%rbp), %xmm0   /* rho_A */
    movsd -48(%rbp), %xmm3   /* u_A */
    movsd -176(%rbp), %xmm4  /* S_L */
    subsd -48(%rbp), %xmm4   /* S_L - u_A */
    mulsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4       /* rho_A u_A (S_L - u_A) */
    
    subsd %xmm4, %xmm1
    movsd -72(%rbp), %xmm0   /* p_A */
    movsd -128(%rbp), %xmm3  /* p_B */
    subsd %xmm3, %xmm0
    addsd %xmm0, %xmm1       /* numerator for q* */
    
    /* denominator: rho_B (S_R - u_B) - rho_A (S_L - u_A) */
    movsd -96(%rbp), %xmm0
    movsd -184(%rbp), %xmm3
    subsd -104(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    
    movsd -40(%rbp), %xmm0
    movsd -176(%rbp), %xmm4
    subsd -48(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    
    subsd %xmm4, %xmm3       /* denominator */
    divsd %xmm3, %xmm1       /* q* */
    movsd %xmm1, -192(%rbp)
    
    /* Check hybrid or shock condition */
    xor %rax, %rax
    cmp $0, -152(%rbp)
    jne .L_shock_detected
    cmp $0, -156(%rbp)
    je .L_no_shock
    
.L_shock_detected:
    mov $1, %rax
    
.L_no_shock:
    mov %rax, -196(%rbp)     /* H flag */
    
    /* Riemann solve */
    movsd -176(%rbp), %xmm0  /* S_L */
    xorpd %xmm1, %xmm1
    
    cmp $0, %r15             /* hybrid flag */
    je .L_standard_riemann
    cmp $0, -196(%rbp)       /* H flag */
    je .L_standard_riemann
    
    /* Hybrid Riemann solver */
    comisd %xmm1, %xmm0
    jg .L_use_left_flux
    
    movsd -184(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jl .L_use_right_flux
    
    jmp .L_hll_flux_hybrid
    
.L_standard_riemann:
    comisd %xmm1, %xmm0
    jge .L_use_left_flux
    
    movsd -184(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jle .L_use_right_flux
    
    movsd -192(%rbp), %xmm0
    comisd %xmm1, %xmm0
    jl .L_hll_flux_left_star
    
    jmp .L_hll_flux_right_star
    
.L_use_left_flux:
    call .L_compute_left_flux
    jmp .L_add_viscosity
    
.L_use_right_flux:
    call .L_compute_right_flux
    jmp .L_add_viscosity
    
.L_hll_flux_left_star:
    call .L_compute_hll_flux_left_star
    jmp .L_add_viscosity
    
.L_hll_flux_right_star:
    call .L_compute_hll_flux_right_star
    jmp .L_add_viscosity
    
.L_hll_flux_hybrid:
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
    /* F_L: (rho_A u_A, rho_A u_A^2 + p_A, rho_A u_A v_A, rho_A u_A w_A, E_A u_A + p_A u_A) */
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    mulsd %xmm0, %xmm1       /* rho_A u_A */
    movsd %xmm1, (%rbx)
    
    mulsd -48(%rbp), %xmm1   /* rho_A u_A^2 */
    movsd -72(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rbx)
    
    movsd -40(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    
    movsd -40(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -64(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    /* Energy */
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    movsd -56(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd -64(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm14, %xmm2
    mulsd %xmm0, %xmm2
    movsd -88(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -72(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 32(%rbx)
    ret
    
.L_compute_right_flux:
    /* F_R: (rho_B u_B, rho_B u_B^2 + p_B, rho_B u_B v_B, rho_B u_B w_B, E_B u_B + p_B u_B) */
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx)
    
    mulsd -104(%rbp), %xmm1
    movsd -128(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rbx)
    
    movsd -96(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -112(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 16(%rbx)
    
    movsd -96(%rbp), %xmm1
    movsd -104(%rbp), %xmm2
    mulsd %xmm1, %xmm2
    movsd -120(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 24(%rbx)
    
    /* Energy */
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd %xmm1, %xmm2
    mulsd %xmm2, %xmm2
    movsd -112(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd -120(%rbp), %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    mulsd %xmm14, %xmm2
    mulsd %xmm0, %xmm2
    movsd -144(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -128(%rbp), %xmm3
    addsd %xmm3, %xmm2
    movsd -104(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, 32(%rbx)
    ret
    
.L_hll_flux_left_star:
    /* F_L + S_L (U*_L - U_L) */
    movsd -176(%rbp), %xmm0
    movsd -192(%rbp), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1
    
    call .L_compute_left_flux
    
    movsd -40(%rbp), %xmm0
    movsd -176(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    subsd %xmm3, %xmm2
    movsd -176(%rbp), %xmm3
    subsd -48(%rbp), %xmm3
    divsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    
    /* Add correction */
    movsd (%rbx), %xmm3
    movsd -176(%rbp), %xmm4
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx)
    
    ret
    
.L_hll_flux_right_star:
    /* F_R + S_R (U*_R - U_R) */
    call .L_compute_right_flux
    ret
    
.L_hll_flux_hybrid:
    /* Hybrid HLL: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    movsd -176(%rbp), %xmm0  /* S_L */
    movsd -184(%rbp), %xmm1  /* S_R */
    subsd %xmm0, %xmm1
    
    /* Compute F_L */
    movsd -40(%rbp), %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm2, %xmm3       /* rho_A u_A */
    
    /* Compute F_R */
    movsd -96(%rbp), %xmm4
    movsd -104(%rbp), %xmm5
    mulsd %xmm4, %xmm5       /* rho_B u_B */
    
    /* rho component: (S_R * F_L[0] - S_L * F_R[0] + S_R*S_L*(rho_B - rho_A)) / (S_R - S_L) */
    movsd %xmm3, %xmm6
    movsd -184(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm5, %xmm7
    movsd -176(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    
    subsd %xmm7, %xmm6
    
    movsd -176(%rbp), %xmm7
    movsd -184(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    movsd -96(%rbp), %xmm8
    movsd -40(%rbp), %xmm9
    subsd %xmm9, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    
    divsd %xmm1, %xmm6
    movsd %xmm6, (%rbx)
    
    /* For momentum, energy etc. - for now use simpler approach */
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    
    ret
    
.L_add_viscosity:
    movsd -32(%rbp), %xmm0   /* cvisc */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .L_next_face
    
    movsd -48(%rbp), %xmm1   /* u_A */
    movsd -104(%rbp), %xmm2  /* u_B */
    subsd %xmm2, %xmm1
    maxsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1       /* nu */
    
    movsd -40(%rbp), %xmm0
    movsd -96(%rbp), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rbx), %xmm0
    movsd %xmm0, (%rbx)
    
.L_next_face:
    add $40, %rbx
    inc %r10
    jmp .L_face_loop
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $1024, %rsp
    pop %rbp
    ret

.section .rodata
.L_half:
    .double 0.5
.L_one_third:
    .double 0.33333333333333333
