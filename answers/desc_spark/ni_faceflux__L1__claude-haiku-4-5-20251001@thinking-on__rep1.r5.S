.section .text
.globl ni_faceflux
.type ni_faceflux, @function

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    
    movq %rdi, %r12              /* n */
    movq %rsi, %r13              /* q */
    movq %rdx, %r14              /* shock */
    movq %rcx, %r15              /* hybrid */
    movq %r8, %rbx               /* flux */
    
    movsd %xmm0, -8(%rbp)        /* tiny */
    movsd %xmm1, -16(%rbp)       /* smalldens */
    movsd %xmm2, -24(%rbp)       /* smallpres */
    movsd %xmm3, -32(%rbp)       /* cvisc */
    
    /* Allocate temp arrays: flat, left, right */
    movq %r12, %r11
    addq $2, %r11                /* n+2 */
    movq %r11, %rax
    imulq $120, %rax             /* (n+2)*120 */
    subq %rax, %rsp
    andq $-16, %rsp
    
    movq %rsp, %r10              /* r10 = flat */
    movq %r10, %r8               /* r8 = left */
    movq %r11, %rax
    imulq $8, %rax
    addq %rax, %r8
    movq %r8, %r9                /* r9 = right */
    movq %r11, %rax
    imulq $56, %rax
    addq %rax, %r9
    
    /* Step 1: Flattening */
    movq $-1, %rcx
.L_flat_loop:
    cmpq %r12, %rcx
    jg .L_flat_done
    
    movq %rcx, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movsd 32(%r13,%rax), %xmm4   /* p[c] */
    movsd 40(%r13,%rax), %xmm5   /* gamma[c] */
    movsd 8(%r13,%rax), %xmm6    /* u[c] */
    
    movq %rcx, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm7   /* p[c-1] */
    
    movq %rcx, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm8   /* p[c+1] */
    
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm0   /* p[c-2] */
    
    movq %rcx, %rax
    addq $5, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm1   /* p[c+2] */
    movsd 8(%r13,%rax), %xmm11   /* u[c+1] */
    
    movsd %xmm8, %xmm2
    subsd %xmm7, %xmm2
    abssd %xmm2
    
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3
    abssd %xmm3
    
    movsd .LC_1e99(%rip), %xmm9
    maxsd %xmm3, %xmm9
    divsd %xmm9, %xmm2           /* b = d1/max(d2,1e-99) */
    
    divsd %xmm4, %xmm2
    movsd %xmm5, %xmm9
    mulsd %xmm4, %xmm9
    divsd %xmm9, %xmm3           /* z = d1/(gamma*p) */
    
    movsd .LC_085(%rip), %xmm9
    subsd %xmm2, %xmm9
    divsd .LC_010(%rip), %xmm9
    maxsd .LC_zero(%rip), %xmm9
    minsd .LC_one(%rip), %xmm9   /* a */
    
    movsd .LC_one(%rip), %xmm4
    
    comisd %xmm6, %xmm11
    jae .L_skip_g_update
    
    movsd .LC_075(%rip), %xmm4
    subsd %xmm3, %xmm4
    divsd .LC_050(%rip), %xmm4
    maxsd .LC_zero(%rip), %xmm4
    minsd .LC_one(%rip), %xmm4
    maxsd %xmm9, %xmm4
    
.L_skip_g_update:
    minsd .LC_one(%rip), %xmm4
    movq %rcx, %rax
    addq $1, %rax
    movsd %xmm4, (%r10,%rax,8)
    
    incq %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    /* Step 2: WENO reconstruction */
    movq $-1, %rcx
.L_face_loop:
    cmpq %r12, %rcx
    jg .L_face_done
    
    movq $0, %rdx
.L_var_loop:
    cmpq $7, %rdx
    jge .L_var_next_cell
    
    /* Load stencil s0..s4 */
    movq %rcx, %rax
    addq $1, %rax
    imulq $7, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm0     /* s0 from cell c-2 */
    
    movq %rcx, %rax
    addq $2, %rax
    imulq $7, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm1     /* s1 */
    
    movq %rcx, %rax
    addq $3, %rax
    imulq $7, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm2     /* s2 */
    
    movq %rcx, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm3     /* s3 */
    
    movq %rcx, %rax
    addq $5, %rax
    imulq $7, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13,%rax), %xmm4     /* s4 from cell c+2 */
    
    /* Compute L1, L2, L3 */
    movsd %xmm0, %xmm5
    mulsd .LC_neg1(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_5(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_2(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6(%rip), %xmm5
    movsd %xmm5, -40(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd .LC_2(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_neg1(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6
    movsd %xmm6, -48(%rbp)
    
    movsd %xmm2, %xmm7
    mulsd .LC_11(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_7(%rip), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC_2(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC_6(%rip), %xmm7
    movsd %xmm7, -56(%rbp)
    
    /* Compute R1, R2, R3 */
    movsd %xmm0, %xmm5
    mulsd .LC_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .LC_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .LC_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .LC_6(%rip), %xmm5
    movsd %xmm5, -64(%rbp)
    
    movsd %xmm1, %xmm6
    mulsd .LC_neg1(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .LC_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .LC_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .LC_6(%rip), %xmm6
    movsd %xmm6, -72(%rbp)
    
    movsd %xmm2, %xmm7
    mulsd .LC_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .LC_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .LC_neg1(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .LC_6(%rip), %xmm7
    movsd %xmm7, -80(%rbp)
    
    /* Compute smoothness b1, b2, b3 */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC_13_12(%rip), %xmm5
    
    movsd %xmm0, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    subsd %xmm1, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC_025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -88(%rbp)
    
    movsd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC_13_12(%rip), %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC_025(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -96(%rbp)
    
    movsd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .LC_13_12(%rip), %xmm7
    
    movsd %xmm2, %xmm8
    mulsd .LC_3(%rip), %xmm8
    movsd %xmm3, %xmm9
    mulsd .LC_4(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .LC_025(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm7, -104(%rbp)
    
    movsd -88(%rbp), %xmm8
    movsd -104(%rbp), %xmm9
    subsd %xmm9, %xmm8
    abssd %xmm8
    movsd %xmm8, -112(%rbp)
    
    /* Left weights */
    movsd -88(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_03(%rip), %xmm9
    movsd %xmm9, -120(%rbp)
    
    movsd -96(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_06(%rip), %xmm9
    movsd %xmm9, -128(%rbp)
    
    subq $8, %rsp
    
    movsd -104(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_01(%rip), %xmm9
    movsd %xmm9, (%rsp)
    
    movsd -120(%rbp), %xmm7
    addsd -128(%rbp), %xmm7
    addsd (%rsp), %xmm7
    
    movsd -120(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd -128(%rbp), %xmm9
    divsd %xmm7, %xmm9
    movsd (%rsp), %xmm10
    divsd %xmm7, %xmm10
    
    movsd -40(%rbp), %xmm6
    mulsd %xmm8, %xmm6
    movsd -48(%rbp), %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm6
    movsd -56(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm6
    
    movq %rcx, %rax
    addq $1, %rax
    movsd (%r10,%rax,8), %xmm7
    
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11
    movsd .LC_one(%rip), %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm12, %xmm2
    addsd %xmm2, %xmm11
    
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd %xmm11, (%r8,%rax)
    
    /* Right weights */
    movsd -88(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_01(%rip), %xmm9
    movsd %xmm9, -120(%rbp)
    
    movsd -96(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_06(%rip), %xmm9
    movsd %xmm9, -128(%rbp)
    
    movsd -104(%rbp), %xmm8
    addsd .LC_1e36(%rip), %xmm8
    movsd -112(%rbp), %xmm9
    divsd %xmm8, %xmm9
    addsd .LC_one(%rip), %xmm9
    mulsd .LC_03(%rip), %xmm9
    movsd %xmm9, (%rsp)
    
    movsd -120(%rbp), %xmm7
    addsd -128(%rbp), %xmm7
    addsd (%rsp), %xmm7
    
    movsd -120(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd -128(%rbp), %xmm9
    divsd %xmm7, %xmm9
    movsd (%rsp), %xmm10
    divsd %xmm7, %xmm10
    
    movsd -64(%rbp), %xmm6
    mulsd %xmm8, %xmm6
    movsd -72(%rbp), %xmm11
    mulsd %xmm9, %xmm11
    addsd %xmm11, %xmm6
    movsd -80(%rbp), %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm6
    
    movq %rcx, %rax
    addq $1, %rax
    movsd (%r10,%rax,8), %xmm7
    
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11
    movsd .LC_one(%rip), %xmm12
    subsd %xmm7, %xmm12
    mulsd %xmm12, %xmm2
    addsd %xmm2, %xmm11
    
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd %xmm11, (%r9,%rax)
    
    /* Monotonicity check */
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %rdx, %rax
    shlq $3, %rax
    
    movsd (%r8,%rax), %xmm10
    movsd (%r9,%rax), %xmm11
    
    movsd %xmm11, %xmm12
    subsd %xmm2, %xmm12
    movsd %xmm2, %xmm13
    subsd %xmm10, %xmm13
    mulsd %xmm13, %xmm12
    comisd .LC_zero(%rip), %xmm12
    ja .L_var_loop_cont
    
    movsd %xmm2, (%r8,%rax)
    movsd %xmm2, (%r9,%rax)
    
.L_var_loop_cont:
    addq $8, %rsp
    incq %rdx
    jmp .L_var_loop
    
.L_var_next_cell:
    /* Enforce minimums */
    movq %rcx, %rax
    addq $1, %rax
    imulq $56, %rax
    
    movsd -16(%rbp), %xmm0
    movsd (%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rax)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r8,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r8,%rax)
    
    movsd -16(%rbp), %xmm0
    movsd (%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%rax)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r9,%rax), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r9,%rax)
    
    incq %rcx
    jmp .L_face_loop
    
.L_face_done:
    /* Step 3 & 4: Riemann fluxes and viscosity */
    xorq %rcx, %rcx
.L_flux_loop:
    cmpq %r12, %rcx
    jle .L_flux_loop_check
    jmp .L_cleanup
    
.L_flux_loop_check:
    movq %rcx, %rax
    imulq $40, %rax
    
    movq %rcx, %r11
    subq $1, %r11
    addq $1, %r11
    imulq $56, %r11
    
    movsd (%r9,%r11), %xmm0      /* rho_L */
    movsd 8(%r9,%r11), %xmm1     /* u_L */
    movsd 16(%r9,%r11), %xmm2    /* v_L */
    movsd 24(%r9,%r11), %xmm3    /* w_L */
    movsd 32(%r9,%r11), %xmm4    /* p_L */
    movsd 40(%r9,%r11), %xmm5    /* gamma_L */
    movsd 48(%r9,%r11), %xmm6    /* re_L */
    
    movq %rcx, %r11
    addq $1, %r11
    imulq $56, %r11
    
    movsd (%r8,%r11), %xmm7      /* rho_R */
    movsd 8(%r8,%r11), %xmm8     /* u_R */
    movsd 16(%r8,%r11), %xmm9    /* v_R */
    movsd 24(%r8,%r11), %xmm10   /* w_R */
    movsd 32(%r8,%r11), %xmm11   /* p_R */
    movsd 40(%r8,%r11), %xmm12   /* gamma_R */
    movsd 48(%r8,%r11), %xmm13   /* re_R */
    
    /* Check tiny threshold */
    movsd -8(%rbp), %xmm14
    minsd %xmm0, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm4, %xmm14
    minsd %xmm11, %xmm14
    
    ucomisd .LC_zero(%rip), %xmm14
    jbe .L_zero_flux
    
    /* Compute flux */
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15
    
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0
    movsd %xmm8, %xmm1
    subsd %xmm15, %xmm1
    minsd %xmm1, %xmm0           /* SL */
    movsd %xmm0, 32(%rsp)
    
    movsd (%r9,%r11), %xmm0
    addsd %xmm14, %xmm0
    movsd 8(%r8,%r11), %xmm1
    addsd %xmm15, %xmm1
    maxsd %xmm1, %xmm0           /* SR */
    movsd %xmm0, 40(%rsp)
    
    /* Simplified HLL/HLLC solver */
    movsd 32(%rsp), %xmm14       /* SL */
    ucomisd .LC_zero(%rip), %xmm14
    ja .L_use_flux_left
    
    movsd 40(%rsp), %xmm14       /* SR */
    ucomisd .LC_zero(%rip), %xmm14
    jb .L_use_flux_right
    
    /* Use HLL average */
    movsd 32(%rsp), %xmm14
    movsd 40(%rsp), %xmm15
    subsd %xmm14, %xmm15
    
    /* Compute F_L and F_R */
    movsd (%r9,%r11), %xmm0      /* rho_L */
    movsd 8(%r9,%r11), %xmm1     /* u_L */
    movsd 16(%r9,%r11), %xmm2    /* v_L */
    movsd 24(%r9,%r11), %xmm3    /* w_L */
    movsd 32(%r9,%r11), %xmm4    /* p_L */
    movsd 48(%r9,%r11), %xmm6    /* re_L */
    
    movq %rcx, %r11
    imulq $40, %r11
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, (%rbx,%r11)
    
    movsd %xmm5, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 8(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rbx,%r11)
    
    movsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%rbx,%r11)
    
    jmp .L_add_visc
    
.L_use_flux_left:
    movsd (%r9,%r11), %xmm0      /* rho_L */
    movsd 8(%r9,%r11), %xmm1     /* u_L */
    movsd 16(%r9,%r11), %xmm2    /* v_L */
    movsd 24(%r9,%r11), %xmm3    /* w_L */
    movsd 32(%r9,%r11), %xmm4    /* p_L */
    movsd 48(%r9,%r11), %xmm6    /* re_L */
    
    movq %rcx, %r11
    imulq $40, %r11
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, (%rbx,%r11)
    
    movsd %xmm5, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 8(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rbx,%r11)
    
    movsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%rbx,%r11)
    
    jmp .L_add_visc
    
.L_use_flux_right:
    movsd (%r8,%r11), %xmm0      /* rho_R */
    movsd 8(%r8,%r11), %xmm1     /* u_R */
    movsd 16(%r8,%r11), %xmm2    /* v_R */
    movsd 24(%r8,%r11), %xmm3    /* w_R */
    movsd 32(%r8,%r11), %xmm4    /* p_R */
    movsd 48(%r8,%r11), %xmm6    /* re_R */
    
    movq %rcx, %r11
    imulq $40, %r11
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, (%rbx,%r11)
    
    movsd %xmm5, %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm4, %xmm9
    movsd %xmm9, 8(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 16(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 24(%rbx,%r11)
    
    movsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 32(%rbx,%r11)
    
    jmp .L_add_visc
    
.L_zero_flux:
    movq $0, (%rbx,%rax)
    movq $0, 8(%rbx,%rax)
    movq $0, 16(%rbx,%rax)
    movq $0, 24(%rbx,%rax)
    movq $0, 32(%rbx,%rax)
    
    jmp .L_flux_next
    
.L_add_visc:
    movsd -32(%rbp), %xmm0
    ucomisd .LC_zero(%rip), %xmm0
    je .L_flux_next
    
    /* Add artificial viscosity */
    movq %rcx, %r11
    subq $1, %r11
    addq $3, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm5    /* u_A */
    
    movq %rcx, %r11
    addq $3, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm6    /* u_B */
    
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    maxsd .LC_zero(%rip), %xmm7
    mulsd %xmm0, %xmm7
    
    /* nu * (C_A - C_B) */
    movq %rcx, %r11
    subq $1, %r11
    addq $3, %r11
    imulq $56, %r11
    
    movsd (%r13,%r11), %xmm0     /* rho_A */
    movsd 8(%r13,%r11), %xmm1    /* u_A */
    movsd 16(%r13,%r11), %xmm2   /* v_A */
    movsd 24(%r13,%r11), %xmm3   /* w_A */
    movsd 48(%r13,%r11), %xmm4   /* re_A */
    
    movq %rcx, %r11
    addq $3, %r11
    imulq $56, %r11
    
    movsd (%r13,%r11), %xmm8     /* rho_B */
    movsd 8(%r13,%r11), %xmm9    /* u_B */
    movsd 16(%r13,%r11), %xmm10  /* v_B */
    movsd 24(%r13,%r11), %xmm11  /* w_B */
    movsd 48(%r13,%r11), %xmm12  /* re_B */
    
    movq %rcx, %r11
    imulq $40, %r11
    
    movsd %xmm0, %xmm5
    subsd %xmm8, %xmm5
    mulsd %xmm7, %xmm5
    addsd (%rbx,%r11), %xmm5
    movsd %xmm5, (%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm9, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    addsd 8(%rbx,%r11), %xmm5
    movsd %xmm5, 8(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm10, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    addsd 16(%rbx,%r11), %xmm5
    movsd %xmm5, 16(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm8, %xmm6
    mulsd %xmm11, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm7, %xmm5
    addsd 24(%rbx,%r11), %xmm5
    movsd %xmm5, 24(%rbx,%r11)
    
    movsd %xmm0, %xmm5
    mulsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    mulsd .LC_half(%rip), %xmm5
    movsd %xmm4, %xmm6
    addsd %xmm5, %xmm6
    
    movsd %xmm8, %xmm5
    mulsd %xmm8, %xmm5
    mulsd %xmm9, %xmm5
    mulsd .LC_half(%rip), %xmm5
    movsd %xmm12, %xmm9
    addsd %xmm5, %xmm9
    
    subsd %xmm9, %xmm6
    mulsd %xmm7, %xmm6
    addsd 32(%rbx,%r11), %xmm6
    movsd %xmm6, 32(%rbx,%r11)
    
.L_flux_next:
    incq %rcx
    jmp .L_flux_loop
    
.L_cleanup:
    movq %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.LC_zero: .double 0.0
.LC_one: .double 1.0
.LC_half: .double 0.5
.LC_neg1: .double -1.0
.LC_01: .double 0.1
.LC_03: .double 0.3
.LC_06: .double 0.6
.LC_025: .double 0.25
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_6: .double 6.0
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_010: .double 0.10
.LC_050: .double 0.50
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_13_12: .double 1.083333333333333
.LC_1e36: .double 1e-36
.LC_1e99: .double 1e-99

.macro abssd xmm
    andpd .LC_abs_mask(%rip), \xmm
.endm

.section .rodata
.align 8
.LC_abs_mask: .quad 0x7FFFFFFFFFFFFFFF
