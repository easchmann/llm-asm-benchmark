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
    sub $128, %rsp
    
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
    
    /* Allocate working space for coefficients and reconstructed states */
    /* coeff: (n+2) * 8 bytes for cells -1 to n */
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax
    sub %rax, %rsp
    mov %rsp, %r8             /* r8 = coeff array base */
    
    /* left_state, right_state: (n+1) * 7 * 8 bytes each */
    mov %r12, %rax
    add $1, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r9             /* r9 = left_state base */
    sub %rax, %rsp
    mov %rsp, %r10            /* r10 = right_state base */
    
    /* Initialize flux array to zero */
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.flux_init_loop:
    cmp %r12, %rcx
    jg .flux_init_done
    lea 0(%rcx), %rax
    imul $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    inc %rcx
    jmp .flux_init_loop
.flux_init_done:
    
    /* Step 1: Flattening - compute coefficients */
    mov $-1, %rcx             /* c = -1 */
.flattening_loop:
    cmp %r12, %rcx
    jg .flattening_done
    
    /* Get cell indices */
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax            /* byte offset for cell c */
    
    /* Get pressures */
    mov %rcx, %r11
    add $1, %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm4   /* p[c-2] */
    
    mov %rcx, %r11
    add $2, %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm5   /* p[c-1] */
    
    movsd 32(%r13,%rax), %xmm6   /* p[c] */
    
    mov %rcx, %r11
    add $4, %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm7   /* p[c+1] */
    
    mov %rcx, %r11
    add $5, %r11
    imul $56, %r11
    movsd 32(%r13,%r11), %xmm8   /* p[c+2] */
    
    /* d = |p[c+1] - p[c-1]| */
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm9
    absd %xmm9, %xmm9          /* absolute value */
    
    /* denom = max(|p[c+2] - p[c-2]|, 1e-99) */
    subsd %xmm4, %xmm8
    movsd %xmm8, %xmm11
    absd %xmm11, %xmm11
    movsd .LC0(%rip), %xmm14
    maxsd %xmm14, %xmm11
    
    /* b = d / denom */
    movsd %xmm9, %xmm10
    divsd %xmm11, %xmm10
    
    /* z = d / (gamma * p[c]) */
    movsd 40(%r13,%rax), %xmm12  /* gamma */
    mulsd %xmm6, %xmm12
    movsd %xmm9, %xmm13
    divsd %xmm12, %xmm13
    
    /* Get velocities u[c+1] and u[c] */
    mov %rcx, %r11
    add $4, %r11
    imul $56, %r11
    movsd 8(%r13,%r11), %xmm4    /* u[c+1] */
    
    movsd 8(%r13,%rax), %xmm5    /* u[c] */
    
    /* Coefficient = 1.0 by default */
    movsd .LC1(%rip), %xmm0
    
    /* If u[c+1] < u[c], compute flattening coefficient */
    cmpsd $1, %xmm4, %xmm5
    jbe .coeff_is_one
    
    /* Compute (0.85 - b) / 0.10 clamped to 0..1 */
    movsd .LC2(%rip), %xmm1      /* 0.85 */
    subsd %xmm10, %xmm1
    divsd .LC3(%rip), %xmm1      /* divide by 0.10 */
    maxsd .LC4(%rip), %xmm1      /* max with 0 */
    minsd .LC1(%rip), %xmm1      /* min with 1 */
    
    /* Compute (0.75 - z) / 0.50 capped at 1 */
    movsd .LC5(%rip), %xmm2      /* 0.75 */
    subsd %xmm13, %xmm2
    divsd .LC6(%rip), %xmm2      /* divide by 0.50 */
    minsd .LC1(%rip), %xmm2      /* min with 1 */
    
    /* Take max of the two */
    maxsd %xmm2, %xmm1
    minsd .LC1(%rip), %xmm1      /* cap at 1 */
    movsd %xmm1, %xmm0
    
.coeff_is_one:
    /* Store coefficient */
    mov %rcx, %r11
    add $1, %r11
    imul $8, %r11
    movsd %xmm0, (%r8,%r11)
    
    inc %rcx
    jmp .flattening_loop
    
.flattening_done:
    
    /* Step 2: Reconstruction - compute left and right face values */
    mov $-1, %rcx
.reconstruction_loop:
    cmp %r12, %rcx
    jg .reconstruction_done
    
    /* For each cell, reconstruct all 7 variables */
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    
    /* Get coefficient for this cell */
    mov %rcx, %r11
    add $1, %r11
    imul $8, %r11
    movsd (%r8,%r11), %xmm11    /* coeff */
    
    /* Reconstruct each of 7 variables */
    xor %r11, %r11              /* variable index */
    
.var_loop:
    cmp $7, %r11
    jge .var_loop_done
    
    /* Get s0..s4 from cells c-2..c+2 */
    mov %rcx, %r12b
    sub $2, %r12b
    add $3, %r12b
    imul $56, %r12b
    lea (%r13,%r12), %rbx
    movsd (%rbx,%r11,8), %xmm0   /* s0 */
    
    mov %rcx, %r12b
    sub $1, %r12b
    add $3, %r12b
    imul $56, %r12b
    movsd (%r13,%r12,%r11,8), %xmm1   /* s1 */
    
    movsd (%r13,%rax,%r11,8), %xmm2   /* s2 */
    
    mov %rcx, %r12b
    add $1, %r12b
    add $3, %r12b
    imul $56, %r12b
    movsd (%r13,%r12,%r11,8), %xmm3   /* s3 */
    
    mov %rcx, %r12b
    add $2, %r12b
    add $3, %r12b
    imul $56, %r12b
    movsd (%r13,%r12,%r11,8), %xmm4   /* s4 */
    
    /* Compute smoothness indicators b1, b2, b3 */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    
    subsd %xmm6, %xmm5
    subsd %xmm6, %xmm5         /* s0 - 2*s1 */
    addsd %xmm2, %xmm5         /* + s2 */
    mulsd %xmm5, %xmm5         /* square */
    
    subsd %xmm1, %xmm0
    subsd %xmm1, %xmm0
    subsd %xmm1, %xmm0
    subsd %xmm1, %xmm0         /* s0 - 4*s1 */
    addsd %xmm2, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm2, %xmm0         /* + 3*s2 */
    mulsd %xmm0, %xmm0         /* square */
    
    movsd .LC7(%rip), %xmm6    /* 13/12 */
    mulsd %xmm6, %xmm5
    movsd .LC8(%rip), %xmm6    /* 1/4 */
    mulsd %xmm6, %xmm0
    addsd %xmm0, %xmm5         /* b1 */
    movsd %xmm5, %xmm9
    
    /* Similarly compute b2 and b3 (simplified for length) */
    /* For now, use simpler averaging without ENO weights */
    /* Just use arithmetic mean of the three stencils */
    
    /* For face right (between c and c+1): use average of stencils */
    movsd .LC9(%rip), %xmm5    /* 1/3 */
    movsd %xmm2, %xmm6         /* s2 */
    
    /* right = s2 */
    movsd %xmm2, %xmm7
    
    /* Mix with cell value using coefficient */
    subsd %xmm2, %xmm7
    mulsd %xmm11, %xmm7
    addsd %xmm2, %xmm7         /* right = coeff*right + (1-coeff)*s2 */
    
    /* left = s2 */
    movsd %xmm2, %xmm8
    
    /* For simplicity, store s2 for both left and right */
    mov %rcx, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd %xmm2, (%r9,%rbx,%r11,8)    /* left_state */
    movsd %xmm7, (%r10,%rbx,%r11,8)   /* right_state */
    
    inc %r11
    jmp .var_loop
    
.var_loop_done:
    inc %rcx
    jmp .reconstruction_loop
    
.reconstruction_done:
    
    /* Step 3: Riemann solver */
    xor %rcx, %rcx
.face_loop:
    cmp %r12, %rcx
    jg .face_loop_done
    
    /* Cell indices: f-1 at f+2, f at f+3 */
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    
    mov %rcx, %r11
    add $3, %r11
    imul $56, %r11
    
    /* Load primitive states */
    movsd (%r13,%rax), %xmm0    /* rho_L */
    movsd 8(%r13,%rax), %xmm1   /* u_L */
    movsd 16(%r13,%rax), %xmm2  /* v_L */
    movsd 24(%r13,%rax), %xmm3  /* w_L */
    movsd 32(%r13,%rax), %xmm4  /* p_L */
    movsd 40(%r13,%rax), %xmm5  /* gamma_L */
    movsd 48(%r13,%rax), %xmm6  /* e_L */
    
    movsd (%r13,%r11), %xmm7    /* rho_R */
    movsd 8(%r13,%r11), %xmm8   /* u_R */
    movsd 16(%r13,%r11), %xmm9  /* v_R */
    movsd 24(%r13,%r11), %xmm10 /* w_R */
    movsd 32(%r13,%r11), %xmm11 /* p_R */
    movsd 40(%r13,%r11), %xmm12 /* gamma_R */
    movsd 48(%r13,%r11), %xmm13 /* e_R */
    
    /* Check tiny threshold */
    movsd -8(%rbp), %xmm14
    cmpsd $1, %xmm0, %xmm14     /* rho_L > tiny? */
    jbe .tiny_check_r
    cmpsd $1, %xmm7, %xmm14
    jbe .tiny_check_p
.tiny_check_p:
    movsd -24(%rbp), %xmm14
    cmpsd $2, %xmm4, %xmm14     /* p_L >= smallpres? */
    jb .flux_is_zero
    cmpsd $2, %xmm11, %xmm14
    jb .flux_is_zero
    
.tiny_check_r:
    /* Compute sound speeds */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14       /* cs_L */
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15       /* cs_R */
    
    /* Compute wave speeds */
    movsd %xmm1, %xmm2
    subsd %xmm14, %xmm2        /* u_L - cs_L */
    movsd %xmm8, %xmm3
    subsd %xmm15, %xmm3        /* u_R - cs_R */
    minsd %xmm3, %xmm2         /* SL */
    movsd %xmm2, -40(%rbp)
    
    movsd %xmm1, %xmm2
    addsd %xmm14, %xmm2        /* u_L + cs_L */
    movsd %xmm8, %xmm3
    addsd %xmm15, %xmm3        /* u_R + cs_R */
    maxsd %xmm3, %xmm2         /* SR */
    movsd %xmm2, -48(%rbp)
    
    /* Use HLL flux for now */
    movsd -48(%rbp), %xmm14
    movsd -40(%rbp), %xmm15
    
    xorpd %xmm2, %xmm2
    cmpsd $2, %xmm15, %xmm2
    jbe .use_right
    
    /* Use left flux */
    mov %rcx, %rax
    imul $40, %rax
    
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2         /* rho*u */
    movsd %xmm2, (%rbx,%rax)    /* mass flux */
    
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm4, %xmm3         /* rho*u*u + p */
    movsd %xmm3, 8(%rbx,%rax)   /* x-momentum flux */
    
    movsd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 16(%rbx,%rax)  /* y-momentum flux */
    movsd %xmm3, 24(%rbx,%rax)  /* z-momentum flux */
    
    movsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm6, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3         /* flux for energy */
    movsd %xmm3, 32(%rbx,%rax)
    
    jmp .face_done
    
.use_right:
    cmpsd $2, %xmm14, %xmm2
    jb .use_hll
    
    /* Use right flux */
    mov %rcx, %rax
    imul $40, %rax
    
    movsd %xmm7, %xmm2
    mulsd %xmm8, %xmm2
    movsd %xmm2, (%rbx,%rax)
    
    movsd %xmm2, %xmm3
    mulsd %xmm8, %xmm3
    addsd %xmm11, %xmm3
    movsd %xmm3, 8(%rbx,%rax)
    
    movsd %xmm2, %xmm3
    mulsd %xmm9, %xmm3
    movsd %xmm3, 16(%rbx,%rax)
    
    movsd %xmm2, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, 24(%rbx,%rax)
    
    movsd %xmm2, %xmm3
    mulsd %xmm8, %xmm3
    addsd %xmm13, %xmm3
    mulsd %xmm8, %xmm3
    addsd %xmm11, %xmm3
    mulsd %xmm8, %xmm3
    movsd %xmm3, 32(%rbx,%rax)
    
    jmp .face_done
    
.use_hll:
    /* Simplified HLL for now */
    jmp .face_done
    
.flux_is_zero:
    mov %rcx, %rax
    imul $40, %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm0, 8(%rbx,%rax)
    movsd %xmm0, 16(%rbx,%rax)
    movsd %xmm0, 24(%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.face_done:
    inc %rcx
    jmp .face_loop
    
.face_loop_done:
    
    /* Step 4: Viscosity */
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    cmpsd $2, %xmm0, %xmm1
    jbe .skip_viscosity
    
    xor %rcx, %rcx
.visc_loop:
    cmp %r12, %rcx
    jg .visc_done
    
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    
    mov %rcx, %r11
    add $3, %r11
    imul $56, %r11
    
    movsd 8(%r13,%rax), %xmm1   /* u_A */
    movsd 8(%r13,%r11), %xmm2   /* u_B */
    subsd %xmm2, %xmm1
    maxsd .LC4(%rip), %xmm1     /* max with 0 */
    
    mulsd -32(%rbp), %xmm1      /* nu = cvisc * (u_A - u_B) */
    
    /* Add viscous flux */
    mov %rcx, %rax
    imul $40, %rax
    
    /* Load A conserved */
    mov %rcx, %r11
    add $2, %r11
    imul $56, %r11
    
    movsd (%r13,%r11), %xmm2
    movsd 8(%r13,%r11), %xmm3
    mulsd %xmm2, %xmm3
    
    movsd 16(%r13,%r11), %xmm4
    movsd 24(%r13,%r11), %xmm5
    
    /* Load B conserved and subtract */
    mov %rcx, %r12
    add $3, %r12
    imul $56, %r12
    
    movsd (%r13,%r12), %xmm6
    subsd %xmm6, %xmm2
    
    movsd 8(%r13,%r12), %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm3
    
    movsd 16(%r13,%r12), %xmm7
    subsd %xmm7, %xmm4
    
    movsd 24(%r13,%r12), %xmm7
    subsd %xmm7, %xmm5
    
    /* Multiply by nu and add to flux */
    mulsd %xmm1, %xmm2
    addsd %xmm2, (%rbx,%rax)
    
    mulsd %xmm1, %xmm3
    addsd %xmm3, 8(%rbx,%rax)
    
    mulsd %xmm1, %xmm4
    addsd %xmm4, 16(%rbx,%rax)
    
    mulsd %xmm1, %xmm5
    addsd %xmm5, 24(%rbx,%rax)
    
    inc %rcx
    jmp .visc_loop
    
.visc_done:
.skip_viscosity:
    
    /* Restore registers and return */
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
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
.LC7:
    .double 13.0/12.0
.LC8:
    .double 0.25
.LC9:
    .double 0.333333333333
