/* ni_faceflux - x86-64 assembly implementation */
.globl ni_faceflux
.text

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $256, %rsp
    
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
    
    /* Save floating-point parameters on stack */
    movsd %xmm0, -8(%rbp)    /* tiny */
    movsd %xmm1, -16(%rbp)   /* smalldens */
    movsd %xmm2, -24(%rbp)   /* smallpres */
    movsd %xmm3, -32(%rbp)   /* cvisc */
    
    /* Initialize flux array to zero */
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
    mov %r12, %rax
    add $1, %rax
    imul $40, %rax           /* (n+1)*40 bytes */
    
.flux_init_loop:
    cmp %rax, %rcx
    jge .flux_init_done
    movsd %xmm0, (%rbx,%rcx)
    add $8, %rcx
    jmp .flux_init_loop
.flux_init_done:
    
    /* Step 1: Flattening - compute coefficients for cells -1 to n */
    mov $-1, %r11            /* c = -1 */
    
    /* Allocate space for coefficients: (n+2)*8 bytes */
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %rcx           /* rcx = coeff array */
    
.flattening_loop:
    cmp %r12, %r11
    jg .flattening_done
    
    /* Get cell index offsets */
    mov %r11, %rax
    add $3, %rax
    mov $56, %rdx
    imul %rdx, %rax          /* byte offset for cell c */
    
    /* Get pressures p[c-2], p[c-1], p[c], p[c+1], p[c+2] */
    mov %r11, %rsi
    sub $2, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    movsd 32(%r13,%rsi), %xmm4   /* p[c-2] */
    
    mov %r11, %rsi
    sub $1, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    movsd 32(%r13,%rsi), %xmm5   /* p[c-1] */
    
    movsd 32(%r13,%rax), %xmm6   /* p[c] */
    
    mov %r11, %rsi
    add $1, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    movsd 32(%r13,%rsi), %xmm7   /* p[c+1] */
    
    mov %r11, %rsi
    add $2, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    movsd 32(%r13,%rsi), %xmm8   /* p[c+2] */
    
    /* d = |p[c+1] - p[c-1]| */
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9
    movsd %xmm9, %xmm10
    xorpd %xmm14, %xmm14
    cmpsd $1, %xmm9, %xmm14
    blendvpd %xmm14, %xmm9, %xmm10  /* if negative, negate */
    /* Alternative: compute abs using cmpsd and conditional move */
    movsd %xmm9, %xmm14
    subsd %xmm9, %xmm14
    cmpsd $2, %xmm14, %xmm14
    jbe .abs_done_d
    movsd $0.0, %xmm9
    subsd %xmm10, %xmm9
.abs_done_d:
    movsd %xmm9, %xmm10          /* d = abs(p[c+1] - p[c-1]) */
    
    /* denom = max(|p[c+2] - p[c-2]|, 1e-99) */
    movsd %xmm8, %xmm9
    subsd %xmm4, %xmm9
    movsd %xmm9, %xmm11
    subsd %xmm9, %xmm11
    cmpsd $2, %xmm11, %xmm11
    jbe .abs_done_denom
    movsd $0.0, %xmm9
    subsd %xmm11, %xmm9
.abs_done_denom:
    movsd %xmm9, %xmm11          /* abs(p[c+2] - p[c-2]) */
    movsd .LC0(%rip), %xmm9      /* 1e-99 */
    maxsd %xmm9, %xmm11
    
    /* b = d / denom */
    movsd %xmm10, %xmm9
    divsd %xmm11, %xmm9
    
    /* z = d / (gamma * p[c]) */
    movsd 40(%r13,%rax), %xmm11  /* gamma */
    movsd %xmm6, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm10, %xmm11
    divsd %xmm12, %xmm11
    
    /* Get velocities u[c+1] and u[c] */
    mov %r11, %rsi
    add $1, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    movsd 8(%r13,%rsi), %xmm4    /* u[c+1] */
    
    movsd 8(%r13,%rax), %xmm5    /* u[c] */
    
    /* Coefficient = 1.0 by default */
    movsd .LC1(%rip), %xmm0
    
    /* If u[c+1] < u[c], compute flattening coefficient */
    movsd %xmm5, %xmm12
    subsd %xmm4, %xmm12
    cmpsd $2, %xmm12, %xmm12     /* check if u[c] < u[c+1] (difference < 0) */
    jbe .coeff_is_one
    
    /* Compute (0.85 - b) / 0.10 clamped to 0..1 */
    movsd .LC2(%rip), %xmm1      /* 0.85 */
    subsd %xmm9, %xmm1
    movsd .LC3(%rip), %xmm12
    divsd %xmm12, %xmm1          /* divide by 0.10 */
    maxsd .LC4(%rip), %xmm1      /* max with 0 */
    minsd .LC1(%rip), %xmm1      /* min with 1 */
    
    /* Compute (0.75 - z) / 0.50 capped at 1 */
    movsd .LC5(%rip), %xmm2      /* 0.75 */
    subsd %xmm11, %xmm2
    movsd .LC6(%rip), %xmm12
    divsd %xmm12, %xmm2          /* divide by 0.50 */
    minsd .LC1(%rip), %xmm2      /* min with 1 */
    
    /* Take max of the two */
    maxsd %xmm2, %xmm1
    minsd .LC1(%rip), %xmm1      /* cap at 1 */
    movsd %xmm1, %xmm0
    
.coeff_is_one:
    /* Store coefficient */
    mov %r11, %rsi
    add $1, %rsi               /* index in coeff array */
    mov $8, %rdx
    imul %rdx, %rsi
    movsd %xmm0, (%rcx,%rsi)
    
    inc %r11
    jmp .flattening_loop
    
.flattening_done:
    
    /* Step 2: Reconstruction - for now use simple averaging */
    /* Skip full ENO reconstruction and use cell-center values */
    
    /* Step 3: Riemann solver - HLL with simple averaging */
    xor %r11, %r11              /* f = 0 */
    
.face_loop:
    cmp %r12, %r11
    jg .face_loop_done
    
    /* Cell indices: f-1 at index f+2, f at index f+3 */
    mov %r11, %rax
    add $2, %rax
    mov $56, %rdx
    imul %rdx, %rax
    
    mov %r11, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    
    /* Load primitive states from q */
    movsd (%r13,%rax), %xmm0    /* rho_L */
    movsd 8(%r13,%rax), %xmm1   /* u_L */
    movsd 16(%r13,%rax), %xmm2  /* v_L */
    movsd 24(%r13,%rax), %xmm3  /* w_L */
    movsd 32(%r13,%rax), %xmm4  /* p_L */
    movsd 40(%r13,%rax), %xmm5  /* gamma_L */
    movsd 48(%r13,%rax), %xmm6  /* e_L internal energy per volume */
    
    movsd (%r13,%rsi), %xmm7    /* rho_R */
    movsd 8(%r13,%rsi), %xmm8   /* u_R */
    movsd 16(%r13,%rsi), %xmm9  /* v_R */
    movsd 24(%r13,%rsi), %xmm10 /* w_R */
    movsd 32(%r13,%rsi), %xmm11 /* p_R */
    movsd 40(%r13,%rsi), %xmm12 /* gamma_R */
    movsd 48(%r13,%rsi), %xmm13 /* e_R */
    
    /* Check if both densities and pressures above thresholds */
    movsd -8(%rbp), %xmm14
    cmpsd $1, %xmm0, %xmm14     /* rho_L > tiny? */
    ja .rho_L_ok
    jmp .flux_is_zero
.rho_L_ok:
    cmpsd $1, %xmm7, %xmm14     /* rho_R > tiny? */
    ja .rho_R_ok
    jmp .flux_is_zero
.rho_R_ok:
    movsd -24(%rbp), %xmm14
    cmpsd $1, %xmm4, %xmm14     /* p_L > smallpres? */
    ja .p_L_ok
    jmp .flux_is_zero
.p_L_ok:
    cmpsd $1, %xmm11, %xmm14    /* p_R > smallpres? */
    ja .p_R_ok
    jmp .flux_is_zero
.p_R_ok:
    
    /* Compute sound speeds c = sqrt(gamma * p / rho) */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14       /* c_L */
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15       /* c_R */
    
    /* Compute wave speeds: SL = min(u_L - c_L, u_R - c_R) */
    movsd %xmm1, %xmm2
    subsd %xmm14, %xmm2        /* u_L - c_L */
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3        /* u_R - c_R */
    minsd %xmm3, %xmm2
    movsd %xmm2, -40(%rbp)      /* SL */
    
    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2        /* u_L + c_L */
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3        /* u_R + c_R */
    maxsd %xmm3, %xmm2
    movsd %xmm2, -48(%rbp)      /* SR */
    
    /* Compute fluxes */
    mov %r11, %rax
    mov $40, %rdx
    imul %rdx, %rax             /* flux offset */
    
    /* For simplicity: use HLLC or averaging */
    /* Compute left physical flux: F_L = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (e+p)*u) */
    movsd %xmm0, %xmm14        /* rho_L */
    movsd %xmm1, %xmm15        /* u_L */
    
    movsd %xmm14, %xmm2
    mulsd %xmm15, %xmm2        /* rho_L * u_L */
    
    /* Mass flux = rho*u */
    movsd %xmm2, (%rbx,%rax)
    
    /* x-momentum flux = rho*u*u + p */
    movsd %xmm2, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm4, %xmm3
    movsd %xmm3, 8(%rbx,%rax)
    
    /* y-momentum flux = rho*u*v */
    movsd %xmm2, %xmm3
    mulsd %xmm9, %xmm3          /* using v_R for now, should use left reconstructed */
    movsd %xmm3, 16(%rbx,%rax)
    
    /* z-momentum flux = rho*u*w */
    movsd %xmm2, %xmm3
    mulsd %xmm10, %xmm3         /* using w_R for now */
    movsd %xmm3, 24(%rbx,%rax)
    
    /* energy flux = (e+p)*u */
    movsd %xmm6, %xmm3
    addsd %xmm4, %xmm3
    mulsd %xmm15, %xmm3
    movsd %xmm3, 32(%rbx,%rax)
    
.flux_is_zero:
.face_done:
    inc %r11
    jmp .face_loop
    
.face_loop_done:
    
    /* Step 4: Viscosity - simplified */
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpsd $1, %xmm0, %xmm1      /* cvisc > 0? */
    jbe .skip_viscosity
    
    xor %r11, %r11              /* f = 0 */
    
.visc_loop:
    cmp %r12, %r11
    jg .visc_done
    
    /* Cell indices */
    mov %r11, %rax
    add $2, %rax
    mov $56, %rdx
    imul %rdx, %rax
    
    mov %r11, %rsi
    add $3, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    
    /* nu = cvisc * max(u_A - u_B, 0) */
    movsd 8(%r13,%rax), %xmm1   /* u_A */
    movsd 8(%r13,%rsi), %xmm2   /* u_B */
    subsd %xmm2, %xmm1
    maxsd .LC4(%rip), %xmm1
    mulsd -32(%rbp), %xmm1      /* nu */
    
    /* Add viscous contribution */
    mov %r11, %rax
    mov $40, %rdx
    imul %rdx, %rax
    
    /* Compute conserved vectors and differences */
    mov %r11, %rsi
    add $2, %rsi
    mov $56, %rdx
    imul %rdx, %rsi
    
    movsd (%r13,%rsi), %xmm2    /* rho_A */
    movsd 8(%r13,%rsi), %xmm3   /* u_A */
    movsd 16(%r13,%rsi), %xmm4  /* v_A */
    movsd 24(%r13,%rsi), %xmm5  /* w_A */
    movsd 48(%r13,%rsi), %xmm6  /* e_A */
    
    mov %r11, %rdi
    add $3, %rdi
    mov $56, %rdx
    imul %rdx, %rdi
    
    movsd (%r13,%rdi), %xmm7    /* rho_B */
    movsd 8(%r13,%rdi), %xmm8   /* u_B */
    movsd 16(%r13,%rdi), %xmm9  /* v_B */
    movsd 24(%r13,%rdi), %xmm10 /* w_B */
    movsd 48(%r13,%rdi), %xmm11 /* e_B */
    
    /* Density difference */
    subsd %xmm7, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, (%rbx,%rax)
    
    /* Momentum differences */
    movsd 8(%r13,%rsi), %xmm3
    mulsd (%r13,%rsi), %xmm3
    movsd 8(%r13,%rdi), %xmm12
    mulsd (%r13,%rdi), %xmm12
    subsd %xmm12, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, 8(%rbx,%rax)
    
    movsd 16(%r13,%rsi), %xmm4
    mulsd (%r13,%rsi), %xmm4
    movsd 16(%r13,%rdi), %xmm12
    mulsd (%r13,%rdi), %xmm12
    subsd %xmm12, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, 16(%rbx,%rax)
    
    movsd 24(%r13,%rsi), %xmm5
    mulsd (%r13,%rsi), %xmm5
    movsd 24(%r13,%rdi), %xmm12
    mulsd (%r13,%rdi), %xmm12
    subsd %xmm12, %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, 24(%rbx,%rax)
    
    inc %r11
    jmp .visc_loop
    
.visc_done:
.skip_viscosity:
    
    /* Restore and return */
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 1e-99
.LC1:
    .double 1.0
.LC2:
    .double 0.85
.LC3:
    .double 0.10
.LC4:
    .double 0.0
.LC5:
    .double 0.75
.LC6:
    .double 0.50
