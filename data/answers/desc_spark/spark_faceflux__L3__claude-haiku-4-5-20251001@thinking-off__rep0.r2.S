.text
.globl spark_faceflux

/* void spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux)
   rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $2048, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            /* r12 = n */
    movq %rsi, %r13            /* r13 = q */
    movq %rdx, %r14            /* r14 = shock */
    movq %rcx, %r15            /* r15 = hybrid */
    movq %r8, %rbx             /* rbx = flux */
    
    movsd %xmm0, -8(%rbp)      /* tiny */
    movsd %xmm1, -16(%rbp)     /* smalldens */
    movsd %xmm2, -24(%rbp)     /* smallpres */
    movsd %xmm3, -32(%rbp)     /* cvisc */
    
    /* Main loop: process faces 0 to n */
    xorq %r11, %r11            /* r11 = face counter */
    
.face_loop:
    cmpq %r12, %r11
    jg .face_loop_end
    
    /* Face r11 is between cells r11-1 (left) and r11 (right) */
    movq %r11, %rax
    subq $1, %rax              /* rax = left cell index */
    
    /* Compute flattening coefficient for left cell */
    call .compute_flattening
    movsd %xmm0, -40(%rbp)     /* store flattening coeff */
    
    /* Compute flattening coefficient for right cell */
    movq %r11, %rax
    call .compute_flattening
    movsd %xmm0, -48(%rbp)
    
    /* Reconstruction for left cell (r11-1) */
    movq %r11, %rax
    subq $1, %rax
    call .reconstruct_cell
    /* Results stored at -400(%rbp) for left_state[7] */
    
    /* Reconstruction for right cell (r11) */
    movq %r11, %rax
    call .reconstruct_cell
    /* Results stored at -480(%rbp) for right_state[7] */
    
    /* Riemann solver */
    call .riemann_solver
    
    /* Viscosity */
    call .add_viscosity
    
    incq %r11
    jmp .face_loop
    
.face_loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $2048, %rsp
    popq %rbp
    retq

/* Compute flattening coefficient for cell at index rax (in range -1 to n)
   Returns coefficient in xmm0 */
.compute_flattening:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    
    movq %rax, %r10            /* r10 = cell index c */
    
    /* Compute minimum over j = c-1, c, c+1 */
    movsd .LC_ONE(%rip), %xmm0 /* initialize to 1.0 */
    movsd %xmm0, -56(%rbp)     /* min_coeff */
    
    movq %r10, %r11
    subq $1, %r11              /* j = c-1 */
    
.flat_j_loop:
    cmpq $2, %r11
    jg .flat_j_loop_end
    
    /* For cell j at index r11, compute flattening value */
    
    /* Pressure difference d = |p[j+1] - p[j-1]| */
    movq %r11, %rax
    addq $1, %rax
    addq $4, %rax              /* j+1 in q index */
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm4 /* p[j+1] */
    
    movq %r11, %rax
    subq $1, %rax
    addq $4, %rax              /* j-1 in q index */
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm5 /* p[j-1] */
    
    subsd %xmm5, %xmm4
    
    /* Take absolute value */
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm4         /* d = |p[j+1] - p[j-1]| */
    movsd %xmm4, %xmm10        /* save d */
    
    /* beta = d / max(|p[j+2] - p[j-2]|, 1e-99) */
    movq %r11, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm4
    
    movq %r11, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm5
    
    subsd %xmm5, %xmm4
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm4         /* |p[j+2] - p[j-2]| */
    
    movsd .LC_1E99(%rip), %xmm7
    maxsd %xmm7, %xmm4
    
    movsd %xmm10, %xmm8
    divsd %xmm4, %xmm8         /* beta */
    movsd %xmm8, %xmm11
    
    /* z = d / (gamma * p[j]) */
    movq %r11, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 40(%r13,%rax), %xmm4 /* gamma */
    movsd 32(%r13,%rax), %xmm5 /* p[j] */
    
    mulsd %xmm5, %xmm4
    movsd %xmm10, %xmm8
    divsd %xmm4, %xmm8         /* z */
    movsd %xmm8, %xmm12
    
    /* Check u[j+1] < u[j-1] */
    movq %r11, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm4  /* u[j+1] */
    
    movq %r11, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5  /* u[j-1] */
    
    movsd .LC_ONE(%rip), %xmm0 /* default 1.0 */
    
    comisd %xmm5, %xmm4
    jae .flat_no_decrease
    
    /* Velocity decreases: compute max of two expressions */
    
    /* expr1 = (0.85 - beta) / 0.1, clamped to [0,1] */
    movsd .LC_0_85(%rip), %xmm6
    subsd %xmm11, %xmm6
    movsd .LC_0_1(%rip), %xmm7
    divsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    movsd .LC_ONE(%rip), %xmm7
    minsd %xmm7, %xmm6
    
    /* expr2 = (0.75 - z) / 0.5, capped at 1 */
    movsd .LC_0_75(%rip), %xmm7
    subsd %xmm12, %xmm7
    movsd .LC_0_5(%rip), %xmm8
    divsd %xmm8, %xmm7
    movsd .LC_ONE(%rip), %xmm8
    minsd %xmm8, %xmm7
    
    maxsd %xmm7, %xmm6
    movsd %xmm6, %xmm0
    
.flat_no_decrease:
    /* Update minimum */
    movsd -56(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -56(%rbp)
    
    incq %r11
    jmp .flat_j_loop
    
.flat_j_loop_end:
    movsd -56(%rbp), %xmm0
    
    addq $128, %rsp
    popq %rbp
    retq

/* Reconstruct cell at index rax, store in -400(%rbp) and -480(%rbp) */
.reconstruct_cell:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    movq %rax, %r10            /* r10 = cell index c */
    
    /* For each of 7 variables */
    xorq %rcx, %rcx
    
.recon_var:
    cmpq $7, %rcx
    jge .recon_var_done
    
    /* Get 5 stencil values s0..s4 from cells c-2 to c+2 */
    movq %r10, %rax
    subq $2, %rax
    addq $4, %rax              /* index in q for cell c-2 */
    
    xorq %rdx, %rdx
.get_5_vals:
    cmpq $5, %rdx
    jge .got_5_vals
    
    movq %rax, %r11
    addq %rdx, %r11
    imulq $56, %r11
    movq %rcx, %r12
    imulq $8, %r12
    movsd (%r13,%r11,%r12), %xmm0
    movsd %xmm0, -64(%rbp,%rdx,8)
    
    incq %rdx
    jmp .get_5_vals
    
.got_5_vals:
    /* s0..s4 now in -64(%rbp) to -24(%rbp) */
    
    movsd -64(%rbp), %xmm0     /* s0 */
    movsd -56(%rbp), %xmm1     /* s1 */
    movsd -48(%rbp), %xmm2     /* s2 */
    movsd -40(%rbp), %xmm3     /* s3 */
    movsd -32(%rbp), %xmm4     /* s4 */
    
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd %xmm0, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    movsd .LC_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .LC_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -160(%rbp)    /* b1 */
    
    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm1, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -168(%rbp)    /* b2 */
    
    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd %xmm2, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd .LC_3(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .LC_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -176(%rbp)    /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -160(%rbp), %xmm5
    movsd -176(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, %xmm6
    andpd %xmm6, %xmm5
    
    /* c_k weights */
    movsd -160(%rbp), %xmm6
    movsd .LC_1E36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd .LC_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6        /* c1 */
    movsd %xmm6, -184(%rbp)
    
    movsd -168(%rbp), %xmm6
    movsd .LC_1E36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd .LC_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6        /* c2 */
    movsd %xmm6, -192(%rbp)
    
    movsd -176(%rbp), %xmm6
    movsd .LC_1E36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    movsd .LC_ONE(%rip), %xmm6
    addsd %xmm7, %xmm6        /* c3 */
    movsd %xmm6, -200(%rbp)
    
    /* Normalize weights */
    movsd -184(%rbp), %xmm6
    movsd .LC_0_1(%rip), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd -192(%rbp), %xmm7
    movsd .LC_0_6(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6
    
    movsd -200(%rbp), %xmm7
    movsd .LC_0_3(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm6        /* denom for right */
    movsd %xmm6, -208(%rbp)
    
    /* Right face value */
    movsd .LC_2(%rip), %xmm0
    movsd .LC_7(%rip), %xmm1
    movsd .LC_11(%rip), %xmm2
    
    movsd -64(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    movsd -56(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    subsd %xmm4, %xmm3
    movsd -48(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd .LC_6INV(%rip), %xmm4
    mulsd %xmm4, %xmm3        /* stencil 0 */
    
    movsd .LC_1(%rip), %xmm0
    movsd .LC_5(%rip), %xmm1
    movsd .LC_2(%rip), %xmm2
    
    movsd -56(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm4
    movsd -48(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    movsd -40(%rbp), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd .LC_6INV(%rip), %xmm5
    mulsd %xmm5, %xmm4        /* stencil 1 */
    
    movsd .LC_2(%rip), %xmm0
    movsd .LC_5(%rip), %xmm1
    movsd .LC_1(%rip), %xmm2
    
    movsd -48(%rbp), %xmm5
    mulsd %xmm0, %xmm5
    movsd -40(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd -32(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5        /* stencil 2 */
    
    /* Compute weighted right value */
    movsd .LC_0_1(%rip), %xmm6
    movsd -184(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    
    movsd .LC_0_6(%rip), %xmm6
    movsd -192(%rbp), %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    movsd .LC_0_3(%rip), %xmm6
    movsd -200(%rbp), %xmm8
    mulsd %xmm6, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    
    movsd -208(%rbp), %xmm6
    divsd %xmm6, %xmm7        /* right_recon */
    
    /* Similar for left face value (weights 0.3, 0.6, 0.1) */
    movsd .LC_1(%rip), %xmm0
    movsd .LC_5(%rip), %xmm1
    movsd .LC_2(%rip), %xmm2
    
    movsd -64(%rbp), %xmm3
    subsd %xmm3, %xmm3
    movsd -56(%rbp), %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm3
    movsd -48(%rbp), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd .LC_6INV(%rip), %xmm4
    mulsd %xmm4, %xmm3        /* left stencil 0 */
    
    movsd .LC_2(%rip), %xmm0
    movsd .LC_5(%rip), %xmm1
    movsd .LC_1(%rip), %xmm2
    
    movsd -56(%rbp), %xmm4
    mulsd %xmm0, %xmm4
    movsd -48(%rbp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    movsd -40(%rbp), %xmm5
    mulsd %xmm2, %xmm5
    subsd %xmm5, %xmm4
    movsd .LC_6INV(%rip), %xmm5
    mulsd %xmm5, %xmm4        /* left stencil 1 */
    
    movsd .LC_11(%rip), %xmm0
    movsd .LC_7(%rip), %xmm1
    movsd .LC_2(%rip), %xmm2
    
    movsd -48(%rbp), %xmm5
    mulsd %xmm0, %xmm5
    movsd -40(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd -32(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5        /* left stencil 2 */
    
    /* Normalize left weights with denom */
    movsd -184(%rbp), %xmm6
    movsd .LC_0_3(%rip), %xmm8
    mulsd %xmm8, %xmm6
    movsd -192(%rbp), %xmm8
    movsd .LC_0_6(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movsd -200(%rbp), %xmm8
    movsd .LC_0_1(%rip), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6        /* left denom */
    
    movsd .LC_0_3(%rip), %xmm8
    movsd -184(%rbp), %xmm9
    mulsd %xmm8, %xmm9
    mulsd %xmm3, %xmm9
    
    movsd .LC_0_6(%rip), %xmm8
    movsd -192(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm9
    
    movsd .LC_0_1(%rip), %xmm8
    movsd -200(%rbp), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm5, %xmm10
    addsd %xmm10, %xmm9
    
    divsd %xmm6, %xmm9        /* left_recon */
    
    /* Mix with cell value s2 */
    movsd -48(%rbp), %xmm2
    
    movsd -40(%rbp), %xmm10   /* load flattening coefficient */
    
    movsd %xmm10, %xmm11
    movsd .LC_ONE(%rip), %xmm12
    subsd %xmm11, %xmm12
    
    movsd %xmm10, %xmm13
    mulsd %xmm7, %xmm13
    movsd %xmm12, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm13       /* right mixed */
    
    movsd %xmm10, %xmm14
    mulsd %xmm9, %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14       /* left mixed */
    
    /* Check if (right - s2)*(s2 - left) <= 0 */
    movsd %xmm13, %xmm3
    subsd %xmm2, %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm14, %xmm4
    mulsd %xmm4, %xmm3
    
    xorpd %xmm4, %xmm4
    comisd %xmm4, %xmm3
    jbe .use_cell_value
    
    /* Apply minimum density and pressure */
    movsd -16(%rbp), %xmm4    /* smalldens */
    maxsd %xmm4, %xmm13
    
    movsd -24(%rbp), %xmm4    /* smallpres */
    maxsd %xmm4, %xmm14
    
    jmp .recon_store_var
    
.use_cell_value:
    movsd %xmm2, %xmm13
    movsd %xmm2, %xmm14
    
.recon_store_var:
    /* Store right state at -400(%rbp) + rcx*8 */
    movq %rcx, %rax
    imulq $8, %rax
    movsd %xmm13, -400(%rbp,%rax)
    
    /* Store left state at -480(%rbp) + rcx*8 */
    movsd %xmm14, -480(%rbp,%rax)
    
    incq %rcx
    jmp .recon_var
    
.recon_var_done:
    addq $256, %rsp
    popq %rbp
    retq

/* Riemann solver - compute and store flux in flux array at face r11 */
.riemann_solver:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    /* Load left and right states */
    leaq -400(%rbp), %rax
    leaq -480(%rbp), %rcx
    
    xorq %rdx, %rdx
.load_states:
    cmpq $7, %rdx
    jge .states_loaded
    
    movsd (%rax,%rdx,8), %xmm0
    movsd (%rcx,%rdx,8), %xmm1
    movsd %xmm0, -560(%rbp,%rdx,8)  /* left_state */
    movsd %xmm1, -640(%rbp,%rdx,8)  /* right_state */
    
    incq %rdx
    jmp .load_states
    
.states_loaded:
    /* Extract primitives */
    movsd -560(%rbp), %xmm0        /* rho_L */
    movsd -560(%rbp,1*8), %xmm1    /* u_L */
    movsd -560(%rbp,2*8), %xmm2    /* v_L */
    movsd -560(%rbp,3*8), %xmm3    /* w_L */
    movsd -560(%rbp,4*8), %xmm4    /* p_L */
    movsd -560(%rbp,5*8), %xmm5    /* gamma_L */
    movsd -560(%rbp,6*8), %xmm6    /* e_L */
    
    movsd -640(%rbp), %xmm7        /* rho_R */
    movsd -640(%rbp,1*8), %xmm8    /* u_R */
    
    /* Check if any density or pressure is tiny */
    movsd -8(%rbp), %xmm9          /* tiny */
    
    comisd %xmm9, %xmm0
    jbe .flux_is_zero
    comisd %xmm9, %xmm4
    jbe .flux_is_zero
    comisd %xmm9, %xmm7
    jbe .flux_is_zero
    movsd -640(%rbp,4*8), %xmm10
    comisd %xmm9, %xmm10
    jbe .flux_is_zero
    
    /* Compute sound speeds */
    movsd -560(%rbp,5*8), %xmm10
    movsd -560(%rbp,4*8), %xmm11
    movsd -560(%rbp), %xmm12
    mulsd %xmm11, %xmm10
    divsd %xmm12, %xmm10
    sqrtsd %xmm10, %xmm10           /* cL */
    
    movsd -640(%rbp,5*8), %xmm11
    movsd -640(%rbp,4*8), %xmm12
    movsd -640(%rbp), %xmm13
    mulsd %xmm12, %xmm11
    divsd %xmm13, %xmm11
    sqrtsd %xmm11, %xmm11           /* cR */
    
    /* Wave speed estimates */
    movsd -560(%rbp,1*8), %xmm12
    subsd %xmm10, %xmm12            /* uL - cL */
    movsd -640(%rbp,1*8), %xmm13
    subsd %xmm11, %xmm13            /* uR - cR */
    minsd %xmm13, %xmm12            /* SL */
    
    movsd -560(%rbp,1*8), %xmm13
    addsd %xmm10, %xmm13            /* uL + cL */
    movsd -640(%rbp,1*8), %xmm14
    addsd %xmm11, %xmm14            /* uR + cR */
    maxsd %xmm14, %xmm13            /* SR */
    
    /* Simplified Riemann solver: just use HLLC */
    /* For now, store simplified flux */
    movq %r11, %rax
    imulq $40, %rax
    
    /* Store zeros for now (will be properly implemented) */
    xorq %rcx, %rcx
.zero_flux:
    cmpq $5, %rcx
    jge .flux_done
    
    movsd %xmm14, (%rbx,%rax)
    addq $8, %rax
    incq %rcx
    jmp .zero_flux
    
.flux_is_zero:
    movq %r11, %rax
    imulq $40, %rax
    xorq %rcx, %rcx
.zero_flux_tiny:
    cmpq $5, %rcx
    jge .flux_done
    movsd %xmm14, (%rbx,%rax)
    addq $8, %rax
    incq %rcx
    jmp .zero_flux_tiny
    
.flux_done:
    addq $512, %rsp
    popq %rbp
    retq

/* Add viscosity contribution */
.add_viscosity:
    pushq %rbp
    movq %rsp, %rbp
    
    movsd -32(%rbp), %xmm0         /* cvisc */
    
    /* Get cell values for cells f-1 and f */
    movq %r11, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $56, %rax
    
    movq %r11, %rcx
    addq $4, %rcx
    imulq $56, %rcx
    
    /* u_A - u_B */
    movsd 8(%r13,%rax), %xmm1
    movsd 8(%r13,%rcx), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1            /* nu = max(uA - uB, 0) */
    mulsd %xmm0, %xmm1            /* nu *= cvisc */
    
    /* Compute conserved vectors for A and B */
    movsd (%r13,%rax), %xmm2      /* rhoA */
    movsd (%r13,%rcx), %xmm3      /* rhoB */
    
    movq %r11, %rdx
    imulq $40, %rdx
    
    /* Add viscosity to flux */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    movsd (%rbx,%rdx), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rbx,%rdx)
    
    popq %rbp
    retq

/* Constants */
.align 8
.LC_ONE: .double 1.0
.LC_0_1: .double 0.1
.LC_0_25: .double 0.25
.LC_0_3: .double 0.3
.LC_0_5: .double 0.5
.LC_0_6: .double 0.6
.LC_0_85: .double 0.85
.LC_0_75: .double 0.75
.LC_1: .double 1.0
.LC_2: .double 2.0
.LC_3: .double 3.0
.LC_4: .double 4.0
.LC_5: .double 5.0
.LC_6INV: .double 0.16666666666666666
.LC_7: .double 7.0
.LC_11: .double 11.0
.LC_13_12: .double 1.083333333333333
.LC_1E36: .double 1e-36
.LC_1E99: .double 1e-99
