.text
.globl spark_faceflux

/* void spark_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux)
   rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $4096, %rsp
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
    
    /* Process face r11 between cells r11-1 and r11 */
    /* Flattening for left cell (r11-1) */
    movq %r11, %rax
    subq $1, %rax
    call .compute_flattening
    movsd %xmm0, -40(%rbp)     /* left_flat */
    
    /* Flattening for right cell (r11) */
    movq %r11, %rax
    call .compute_flattening
    movsd %xmm0, -48(%rbp)     /* right_flat */
    
    /* Reconstruction for left cell (r11-1) */
    movq %r11, %rax
    subq $1, %rax
    call .reconstruct_cell
    /* Left states stored at -400(%rbp) to -432(%rbp) for 7 vars */
    
    /* Reconstruction for right cell (r11) */
    movq %r11, %rax
    call .reconstruct_cell
    /* Right states stored at -500(%rbp) to -532(%rbp) for 7 vars */
    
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
    addq $4096, %rsp
    popq %rbp
    retq

/* Get q value: cell index in rax, variable in rcx. Returns in xmm0 */
.get_q:
    addq $4, %rax              /* adjust to internal cell indexing: cell -4 is at index 0 */
    imulq $56, %rax            /* 7 doubles * 8 bytes per cell */
    movq %rcx, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%r13,%rax,1), %xmm0
    retq

/* Compute flattening coefficient for cell at index rax
   Returns coefficient in xmm0 */
.compute_flattening:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    movq %rax, %r10            /* r10 = cell index c */
    movsd .LC_ONE(%rip), %xmm0
    movsd %xmm0, -56(%rbp)     /* min_coeff = 1.0 */
    
    movq %r10, %r11
    subq $1, %r11              /* j starts at c-1 */
    
.flat_j_loop:
    cmpq $2, %r11
    jg .flat_j_loop_end
    
    /* Get pressure difference d = |p[j+1] - p[j-1]| */
    movq %r11, %rax
    addq $1, %rax
    movq $4, %rcx
    call .get_q
    movsd %xmm0, -64(%rbp)     /* p[j+1] */
    
    movq %r11, %rax
    subq $1, %rax
    movq $4, %rcx
    call .get_q
    movsd %xmm0, -72(%rbp)     /* p[j-1] */
    
    movsd -64(%rbp), %xmm0
    subsd -72(%rbp), %xmm0
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, -80(%rbp)
    movsd -80(%rbp), %xmm1
    andpd %xmm1, %xmm0         /* d = abs */
    movsd %xmm0, -88(%rbp)
    
    /* beta = d / max(|p[j+2] - p[j-2]|, 1e-99) */
    movq %r11, %rax
    addq $2, %rax
    movq $4, %rcx
    call .get_q
    movsd %xmm0, -96(%rbp)
    
    movq %r11, %rax
    subq $2, %rax
    movq $4, %rcx
    call .get_q
    movsd %xmm0, -104(%rbp)
    
    movsd -96(%rbp), %xmm0
    subsd -104(%rbp), %xmm0
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, -80(%rbp)
    movsd -80(%rbp), %xmm1
    andpd %xmm1, %xmm0
    
    movsd .LC_1E99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    
    movsd -88(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)    /* beta */
    
    /* z = d / (gamma * p[j]) */
    movq %r11, %rax
    movq $5, %rcx
    call .get_q
    movsd %xmm0, -120(%rbp)    /* gamma */
    
    movq %r11, %rax
    movq $4, %rcx
    call .get_q
    movsd %xmm0, -128(%rbp)    /* p[j] */
    
    movsd -120(%rbp), %xmm0
    mulsd -128(%rbp), %xmm0
    movsd -88(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -136(%rbp)    /* z */
    
    /* Check if u[j+1] < u[j-1] */
    movq %r11, %rax
    addq $1, %rax
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -144(%rbp)    /* u[j+1] */
    
    movq %r11, %rax
    subq $1, %rax
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -152(%rbp)    /* u[j-1] */
    
    movsd .LC_ONE(%rip), %xmm0 /* default 1.0 */
    
    movsd -144(%rbp), %xmm1
    comisd -152(%rbp), %xmm1
    jae .flat_no_decrease
    
    /* Velocity decreases: compute max */
    /* expr1 = max(0, (0.85 - beta) / 0.1) clamped to [0,1] */
    movsd .LC_0_85(%rip), %xmm2
    subsd -112(%rbp), %xmm2
    movsd .LC_0_1(%rip), %xmm3
    divsd %xmm3, %xmm2
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .LC_ONE(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    /* expr2 = min(1, (0.75 - z) / 0.5) */
    movsd .LC_0_75(%rip), %xmm3
    subsd -136(%rbp), %xmm3
    movsd .LC_0_5(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd .LC_ONE(%rip), %xmm4
    minsd %xmm4, %xmm3
    
    maxsd %xmm3, %xmm2
    movsd %xmm2, %xmm0
    
.flat_no_decrease:
    /* Update minimum */
    movsd -56(%rbp), %xmm1
    minsd %xmm0, %xmm1
    movsd %xmm1, -56(%rbp)
    
    incq %r11
    jmp .flat_j_loop
    
.flat_j_loop_end:
    movsd -56(%rbp), %xmm0
    
    addq $256, %rsp
    popq %rbp
    retq

/* Reconstruct cell at index rax */
/* Stores left state at -400(%rbp) to -432(%rbp), right at -500(%rbp) to -532(%rbp) */
.reconstruct_cell:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    pushq %rbx
    
    movq %rax, %r10            /* r10 = cell index */
    
    xorq %rcx, %rcx            /* variable counter */
    
.recon_var_loop:
    cmpq $7, %rcx
    jge .recon_var_loop_end
    
    /* Load 5 stencil values s0..s4 */
    xorq %rdx, %rdx
.load_stencil:
    cmpq $5, %rdx
    jge .stencil_loaded
    
    movq %r10, %rax
    subq $2, %rax
    addq %rdx, %rax
    call .get_q
    movq %rdx, %r8
    imulq $8, %r8
    movsd %xmm0, -64(%rbp,%r8,1)
    
    incq %rdx
    jmp .load_stencil
    
.stencil_loaded:
    movsd -64(%rbp), %xmm0     /* s0 */
    movsd -56(%rbp), %xmm1     /* s1 */
    movsd -48(%rbp), %xmm2     /* s2 */
    movsd -40(%rbp), %xmm3     /* s3 */
    movsd -32(%rbp), %xmm4     /* s4 */
    
    /* Compute smoothness indicators b1, b2, b3 */
    /* b1 */
    movsd %xmm0, %xmm5
    movsd .LC_2(%rip), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm0, %xmm6
    movsd .LC_4(%rip), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm6
    movsd .LC_3(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    movsd .LC_0_25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -160(%rbp)    /* b1 */
    
    /* b2 */
    movsd %xmm1, %xmm5
    movsd .LC_2(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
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
    
    /* b3 */
    movsd %xmm2, %xmm5
    movsd .LC_2(%rip), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd .LC_13_12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd .LC_3(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    movsd .LC_4(%rip), %xmm6
    movsd %xmm3, %xmm8
    mulsd %xmm6, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd .LC_0_25(%rip), %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -176(%rbp)    /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -160(%rbp), %xmm5
    subsd -176(%rbp), %xmm5
    movq $0x7FFFFFFFFFFFFFFF, %rax
    movq %rax, -184(%rbp)
    movsd -184(%rbp), %xmm6
    andpd %xmm6, %xmm5
    movsd %xmm5, -192(%rbp)
    
    /* c_k = 1 + tau / (b_k + 1e-36) */
    movsd -160(%rbp), %xmm6
    movsd .LC_1E36(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd -192(%rbp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LC_ONE(%rip), %xmm7
    movsd %xmm7, -200(%rbp)    /* c1 */
    
    movsd -168(%rbp), %xmm6
    addsd .LC_1E36(%rip), %xmm6
    movsd -192(%rbp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LC_ONE(%rip), %xmm7
    movsd %xmm7, -208(%rbp)    /* c2 */
    
    movsd -176(%rbp), %xmm6
    addsd .LC_1E36(%rip), %xmm6
    movsd -192(%rbp), %xmm7
    divsd %xmm6, %xmm7
    addsd .LC_ONE(%rip), %xmm7
    movsd %xmm7, -216(%rbp)    /* c3 */
    
    /* Right face stencils and weighted value */
    /* r_stencil[0] = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm0, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    movsd .LC_7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC_11(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -232(%rbp)
    
    /* r_stencil[1] = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd %xmm1, %xmm5
    movsd $0, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd %xmm3, %xmm5
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm5
    addsd %xmm5, %xmm6
    movsd .LC_6INV(%rip), %xmm5
    mulsd %xmm5, %xmm6
    movsd %xmm6, -240(%rbp)
    
    /* r_stencil[2] = (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm2, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -248(%rbp)
    
    /* Right weights: 0.1*c1 + 0.6*c2 + 0.3*c3 */
    movsd -200(%rbp), %xmm5
    movsd .LC_0_1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -208(%rbp), %xmm6
    movsd .LC_0_6(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd -216(%rbp), %xmm6
    movsd .LC_0_3(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -256(%rbp)    /* denom_right */
    
    /* Weighted right value */
    movsd -200(%rbp), %xmm5
    movsd .LC_0_1(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -232(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -208(%rbp), %xmm5
    movsd .LC_0_6(%rip), %xmm7
    mulsd %xmm7, %xmm5
    movsd -240(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd -216(%rbp), %xmm5
    movsd .LC_0_3(%rip), %xmm7
    mulsd %xmm7, %xmm5
    movsd -248(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd -256(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -264(%rbp)    /* right_recon */
    
    /* Left stencils */
    /* l_stencil[0] = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd $0, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -272(%rbp)
    
    /* l_stencil[1] = (2*s1 + 5*s2 - s3) / 6 */
    movsd %xmm1, %xmm5
    movsd .LC_2(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC_5(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -280(%rbp)
    
    /* l_stencil[2] = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd %xmm2, %xmm5
    movsd .LC_11(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd .LC_7(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    movsd .LC_2(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd .LC_6INV(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm5, -288(%rbp)
    
    /* Left weights: 0.3*c1 + 0.6*c2 + 0.1*c3 */
    movsd -200(%rbp), %xmm5
    movsd .LC_0_3(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -208(%rbp), %xmm6
    movsd .LC_0_6(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd -216(%rbp), %xmm6
    movsd .LC_0_1(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -296(%rbp)    /* denom_left */
    
    /* Weighted left value */
    movsd -200(%rbp), %xmm5
    movsd .LC_0_3(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -272(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -208(%rbp), %xmm5
    movsd .LC_0_6(%rip), %xmm7
    mulsd %xmm7, %xmm5
    movsd -280(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd -216(%rbp), %xmm5
    movsd .LC_0_1(%rip), %xmm7
    mulsd %xmm7, %xmm5
    movsd -288(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd -296(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -304(%rbp)    /* left_recon */
    
    /* Mix with cell value s2 */
    movsd %xmm2, %xmm0         /* s2 = cell value */
    movsd -40(%rbp), %xmm1     /* flattening coeff */
    
    movsd .LC_ONE(%rip), %xmm3
    subsd %xmm1, %xmm3         /* 1 - coeff */
    
    movsd -264(%rbp), %xmm4    /* right_recon */
    movsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5         /* right_mixed */
    
    movsd -304(%rbp), %xmm4    /* left_recon */
    movsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6         /* left_mixed */
    
    /* Check monotonicity: (right - s2)*(s2 - left) <= 0 */
    movsd %xmm5, %xmm7
    subsd %xmm0, %xmm7
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    mulsd %xmm8, %xmm7
    
    xorpd %xmm8, %xmm8
    comisd %xmm8, %xmm7
    jbe .use_cell_for_both
    
    /* Apply minimum density and pressure */
    cmpq $0, %rcx
    jne .skip_density_min
    movsd -16(%rbp), %xmm7
    maxsd %xmm7, %xmm5
    maxsd %xmm7, %xmm6
.skip_density_min:
    
    cmpq $4, %rcx
    jne .recon_store
    movsd -24(%rbp), %xmm7
    maxsd %xmm7, %xmm5
    maxsd %xmm7, %xmm6
    
    jmp .recon_store
    
.use_cell_for_both:
    movsd %xmm0, %xmm5
    movsd %xmm0, %xmm6
    
.recon_store:
    /* Store in left and right arrays */
    movq %rcx, %rax
    imulq $8, %rax
    
    movsd %xmm6, -400(%rbp)
    addq %rax, -400(%rbp)
    
    movsd %xmm5, -500(%rbp)
    addq %rax, -500(%rbp)
    
    incq %rcx
    jmp .recon_var_loop
    
.recon_var_loop_end:
    popq %rbx
    addq $512, %rsp
    popq %rbp
    retq

/* Riemann solver - computes flux at face r11 */
.riemann_solver:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    /* Load left and right reconstructed states */
    /* Left state (right face of cell r11-1) is at -400(%rbp) */
    /* Right state (left face of cell r11) is at -500(%rbp) */
    
    movsd -400(%rbp), %xmm0    /* rho_L */
    movsd -408(%rbp), %xmm1    /* u_L */
    movsd -416(%rbp), %xmm2    /* v_L */
    movsd -424(%rbp), %xmm3    /* w_L */
    movsd -432(%rbp), %xmm4    /* p_L */
    
    movsd -500(%rbp), %xmm5    /* rho_R */
    movsd -508(%rbp), %xmm6    /* u_R */
    movsd -516(%rbp), %xmm7    /* v_R */
    movsd -524(%rbp), %xmm8    /* w_R */
    movsd -532(%rbp), %xmm9    /* p_R */
    
    /* Check if densities or pressures are too small */
    movsd -8(%rbp), %xmm10     /* tiny */
    
    movsd $0, %xmm11
    comisd %xmm10, %xmm0
    ja .dens_L_ok
    comisd %xmm11, %xmm0
    jbe .return_zero_flux
.dens_L_ok:
    
    comisd %xmm10, %xmm5
    ja .dens_R_ok
    comisd %xmm11, %xmm5
    jbe .return_zero_flux
.dens_R_ok:
    
    comisd %xmm10, %xmm4
    ja .pres_L_ok
    comisd %xmm11, %xmm4
    jbe .return_zero_flux
.pres_L_ok:
    
    comisd %xmm10, %xmm9
    ja .pres_R_ok
    comisd %xmm11, %xmm9
    jbe .return_zero_flux
.pres_R_ok:
    
    /* Compute sound speeds and wave estimates */
    movsd -424(%rbp), %xmm10   /* gamma_L */
    movsd %xmm10, %xmm11
    mulsd %xmm4, %xmm11
    divsd %xmm0, %xmm11
    sqrtsd %xmm11, %xmm11      /* c_L */
    
    movsd -432(%rbp), %xmm12   /* gamma_R */
    movsd %xmm12, %xmm13
    mulsd %xmm9, %xmm13
    divsd %xmm5, %xmm13
    sqrtsd %xmm13, %xmm13      /* c_R */
    
    /* SL = min(u_L - c_L, u_R - c_R) */
    movsd %xmm1, %xmm14
    subsd %xmm11, %xmm14
    movsd %xmm6, %xmm15
    subsd %xmm13, %xmm15
    minsd %xmm15, %xmm14
    movsd %xmm14, -256(%rbp)   /* SL */
    
    /* SR = max(u_L + c_L, u_R + c_R) */
    movsd %xmm1, %xmm14
    addsd %xmm11, %xmm14
    movsd %xmm6, %xmm15
    addsd %xmm13, %xmm15
    maxsd %xmm15, %xmm14
    movsd %xmm14, -264(%rbp)   /* SR */
    
    /* Total energies */
    movsd %xmm1, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    movsd .LC_0_5(%rip), %xmm15
    mulsd %xmm15, %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm0, %xmm15        /* KE part */
    movsd -440(%rbp), %xmm14   /* e_L (internal energy) */
    addsd %xmm14, %xmm15       /* E_L */
    movsd %xmm15, -272(%rbp)
    
    movsd %xmm6, %xmm14
    mulsd %xmm6, %xmm14
    movsd %xmm7, %xmm15
    mulsd %xmm7, %xmm15
    addsd %xmm15, %xmm14
    movsd %xmm8, %xmm15
    mulsd %xmm8, %xmm15
    addsd %xmm15, %xmm14
    movsd .LC_0_5(%rip), %xmm15
    mulsd %xmm15, %xmm14
    movsd %xmm14, %xmm15
    mulsd %xmm5, %xmm15
    movsd -540(%rbp), %xmm14   /* e_R */
    addsd %xmm14, %xmm15       /* E_R */
    movsd %xmm15, -280(%rbp)
    
    /* Check hybrid flag and shock detection */
    movq %r15, %rax
    cmpq $0, %rax
    je .no_hybrid_check
    
    movq %r11, %rax
    subq $1, %rax
    movq (%r14,%rax,8), %rax   /* shock[f-1] */
    cmpq $0, %rax
    jne .use_hybrid
    
    movq %r11, %rax
    movq (%r14,%rax,8), %rax   /* shock[f] */
    cmpq $0, %rax
    je .no_hybrid_check
    
.use_hybrid:
    /* Hybrid Riemann: use wave-speed formula */
    movsd -256(%rbp), %xmm10   /* SL */
    movsd -264(%rbp), %xmm11   /* SR */
    movsd .LC_ONE(%rip), %xmm12
    
    comisd %xmm12, %xmm10
    jbe .sr_check
    
    /* SL > 0: use left flux */
    movsd %xmm0, %xmm0
    movsd %xmm1, %xmm1
    movsd %xmm2, %xmm2
    movsd %xmm3, %xmm3
    movsd %xmm4, %xmm4
    movsd -272(%rbp), %xmm5
    call .compute_flux
    jmp .flux_done
    
.sr_check:
    xorpd %xmm13, %xmm13
    comisd %xmm13, %xmm11
    jge .riemann_standard
    
    /* SR < 0: use right flux */
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm3
    movsd %xmm9, %xmm4
    movsd -280(%rbp), %xmm5
    call .compute_flux
    jmp .flux_done
    
.no_hybrid_check:
.riemann_standard:
    /* Standard HLL/HLLC Riemann solver */
    movsd -256(%rbp), %xmm10   /* SL */
    movsd -264(%rbp), %xmm11   /* SR */
    xorpd %xmm12, %xmm12
    
    comisd %xmm12, %xmm10
    jle .check_sr
    
    /* SL >= 0: use left flux */
    movsd %xmm0, %xmm0
    movsd %xmm1, %xmm1
    movsd %xmm2, %xmm2
    movsd %xmm3, %xmm3
    movsd %xmm4, %xmm4
    movsd -272(%rbp), %xmm5
    call .compute_flux
    jmp .flux_done
    
.check_sr:
    comisd %xmm12, %xmm11
    jge .compute_hllc
    
    /* SR < 0: use right flux */
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm3
    movsd %xmm9, %xmm4
    movsd -280(%rbp), %xmm5
    call .compute_flux
    jmp .flux_done
    
.compute_hllc:
    /* Use HLLC formula */
    /* qs = (rho_R u_R (SR - u_R) - rho_L u_L (SL - u_L) + p_L - p_R) / (rho_R (SR - u_R) - rho_L (SL - u_L)) */
    
    movsd %xmm5, %xmm12
    movsd -264(%rbp), %xmm13
    subsd %xmm6, %xmm13
    movsd %xmm12, %xmm14
    mulsd %xmm13, %xmm14
    movsd %xmm6, %xmm13
    mulsd %xmm14, %xmm13       /* rho_R u_R (SR - u_R) */
    
    movsd %xmm0, %xmm12
    movsd -256(%rbp), %xmm14
    subsd %xmm1, %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm14, %xmm15
    movsd %xmm1, %xmm14
    mulsd %xmm15, %xmm14       /* rho_L u_L (SL - u_L) */
    
    subsd %xmm14, %xmm13
    addsd %xmm4, %xmm13
    subsd %xmm9, %xmm13        /* numerator for qs */
    
    movsd %xmm5, %xmm12
    movsd -264(%rbp), %xmm14
    subsd %xmm6, %xmm14
    mulsd %xmm14, %xmm12
    movsd %xmm0, %xmm14
    movsd -256(%rbp), %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm15, %xmm14
    subsd %xmm14, %xmm12       /* denominator for qs */
    
    divsd %xmm12, %xmm13
    movsd %xmm13, -288(%rbp)   /* qs */
    
    /* ps = rho_L (SL - u_L) (qs - u_L) + p_L */
    movsd %xmm0, %xmm12
    movsd -256(%rbp), %xmm14
    subsd %xmm1, %xmm14
    mulsd %xmm14, %xmm12
    movsd -288(%rbp), %xmm14
    subsd %xmm1, %xmm14
    mulsd %xmm14, %xmm12
    addsd %xmm4, %xmm12
    movsd %xmm12, -296(%rbp)   /* ps */
    
    /* Check sign of qs */
    movsd -288(%rbp), %xmm12
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm12
    jge .use_left_star
    
    /* qs < 0: check SR */
    movsd -264(%rbp), %xmm14
    comisd %xmm14, %xmm12
    jge .use_right_star
    
    /* qs < 0 and SR < 0: use right flux */
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm3
    movsd %xmm9, %xmm4
    movsd -280(%rbp), %xmm5
    call .compute_flux
    jmp .flux_done
    
.use_left_star:
    /* Use left state with S = SL */
    movsd %xmm0, %xmm14
    movsd -256(%rbp), %xmm15
    subsd %xmm1, %xmm15
    movsd %xmm14, %xmm12
    mulsd %xmm15, %xmm12
    movsd -288(%rbp), %xmm15
    subsd -256(%rbp), %xmm15
    divsd %xmm15, %xmm12       /* r */
    movsd %xmm12, -304(%rbp)
    
    /* Compute left flux */
    movsd %xmm0, %xmm0
    movsd %xmm1, %xmm1
    movsd %xmm2, %xmm2
    movsd %xmm3, %xmm3
    movsd %xmm4, %xmm4
    movsd -272(%rbp), %xmm5
    call .compute_flux
    
    /* Add S * (star state - conserved state) */
    movsd -304(%rbp), %xmm10   /* r */
    movsd %xmm0, %xmm11
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm11
    movsd -288(%rbp), %xmm12
    movsd %xmm11, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, %xmm13
    movsd %xmm0, %xmm14
    subsd %xmm13, %xmm14
    movsd -256(%rbp), %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm6       /* add to flux[1] */
    
    jmp .flux_done
    
.use_right_star:
    /* Use right state with S = SR */
    movsd %xmm5, %xmm14
    movsd -264(%rbp), %xmm15
    subsd %xmm6, %xmm15
    movsd %xmm14, %xmm12
    mulsd %xmm15, %xmm12
    movsd -288(%rbp), %xmm15
    subsd -264(%rbp), %xmm15
    divsd %xmm15, %xmm12       /* r */
    movsd %xmm12, -304(%rbp)
    
    movsd %xmm5, %xmm0
    movsd %xmm6, %xmm1
    movsd %xmm7, %xmm2
    movsd %xmm8, %xmm3
    movsd %xmm9, %xmm4
    movsd -280(%rbp), %xmm5
    call .compute_flux
    
    jmp .flux_done
    
.return_zero_flux:
    xorpd %xmm0, %xmm0
    movq %r11, %rax
    imulq $40, %rax
    movq $5, %rcx
.zero_loop:
    cmpq $0, %rcx
    jle .zero_done
    movsd %xmm0, (%rbx,%rax)
    addq $8, %rax
    decq %rcx
    jmp .zero_loop
.zero_done:
    jmp .viscosity_step
    
.flux_done:
    /* Store flux at face r11 */
    movq %r11, %rax
    imulq $40, %rax
    movsd %xmm0, (%rbx,%rax)
    movsd %xmm1, 8(%rbx,%rax)
    movsd %xmm2, 16(%rbx,%rax)
    movsd %xmm3, 24(%rbx,%rax)
    movsd %xmm4, 32(%rbx,%rax)
    
.viscosity_step:
    addq $512, %rsp
    popq %rbp
    retq

/* Compute physical flux: rho=xmm0, u=xmm1, v=xmm2, w=xmm3, p=xmm4, E=xmm5
   Returns: rho*u=xmm0, rho*u*u+p=xmm1, rho*u*v=xmm2, rho*u*w=xmm3, (E+p)*u=xmm4 */
.compute_flux:
    pushq %rbp
    movq %rsp, %rbp
    
    movsd %xmm0, -8(%rbp)      /* rho */
    movsd %xmm1, -16(%rbp)     /* u */
    movsd %xmm2, -24(%rbp)     /* v */
    movsd %xmm3, -32(%rbp)     /* w */
    movsd %xmm4, -40(%rbp)     /* p */
    movsd %xmm5, -48(%rbp)     /* E */
    
    /* flux[0] = rho * u */
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, %xmm0
    
    /* flux[1] = rho * u * u + p */
    movsd -16(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    movsd -8(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd -40(%rbp), %xmm7
    movsd %xmm7, %xmm1
    
    /* flux[2] = rho * u * v */
    movsd -8(%rbp), %xmm6
    mulsd -16(%rbp), %xmm6
    movsd -24(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, %xmm2
    
    /* flux[3] = rho * u * w */
    movsd -8(%rbp), %xmm6
    mulsd -16(%rbp), %xmm6
    movsd -32(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    movsd %xmm7, %xmm3
    
    /* flux[4] = (E + p) * u */
    movsd -48(%rbp), %xmm6
    addsd -40(%rbp), %xmm6
    movsd -16(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm6, %xmm4
    
    popq %rbp
    retq

/* Add viscosity contribution */
.add_viscosity:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    
    /* Get u_A (left cell, f-1) and u_B (right cell, f) */
    movq %r11, %rax
    subq $1, %rax
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -56(%rbp)     /* u_A */
    
    movq %r11, %rax
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -64(%rbp)     /* u_B */
    
    /* nu = cvisc * max(u_A - u_B, 0) */
    movsd -56(%rbp), %xmm0
    subsd -64(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm1     /* cvisc */
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)     /* nu */
    
    /* Add nu * (conserved_A - conserved_B) to flux */
    /* Get conserved state for cell f-1 */
    movq %r11, %rax
    subq $1, %rax
    
    movq $0, %rcx
    call .get_q
    movsd %xmm0, -80(%rbp)     /* rho_A */
    
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -88(%rbp)     /* u_A */
    
    movq $2, %rcx
    call .get_q
    movsd %xmm0, -96(%rbp)     /* v_A */
    
    movq $3, %rcx
    call .get_q
    movsd %xmm0, -104(%rbp)    /* w_A */
    
    movq $6, %rcx
    call .get_q
    movsd %xmm0, -112(%rbp)    /* e_A */
    
    /* Get conserved state for cell f */
    movq %r11, %rax
    
    movq $0, %rcx
    call .get_q
    movsd %xmm0, -120(%rbp)    /* rho_B */
    
    movq $1, %rcx
    call .get_q
    movsd %xmm0, -128(%rbp)    /* u_B */
    
    /* Simplified: just add viscosity to faces */
    movq %r11, %rax
    imulq $40, %rax
    
    movsd -72(%rbp), %xmm0     /* nu */
    movsd -80(%rbp), %xmm1
    subsd -120(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rbx,%rax), %xmm1
    movsd %xmm1, (%rbx,%rax)
    
    addq $512, %rsp
    popq %rbp
    retq

.align 8
.LC_ONE: .double 1.0
.LC_0_1: .double 0.1
.LC_0_25: .double 0.25
.LC_0_3: .double 0.3
.LC_0_5: .double 0.5
.LC_0_6: .double 0.6
.LC_0_85: .double 0.85
.LC_0_75: .double 0.75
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
