.text
.globl ni_faceflux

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

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp
    
    movq %rdi, %r12            /* r12 = n */
    movq %rsi, %r13            /* r13 = q */
    movq %rdx, %r14            /* r14 = shock */
    movq %r8, %r15             /* r15 = flux */
    movq %rcx, %rbx            /* rbx = hybrid */
    
    movsd %xmm0, 0(%rsp)       /* tiny */
    movsd %xmm1, 8(%rsp)       /* smalldens */
    movsd %xmm2, 16(%rsp)      /* smallpres */
    movsd %xmm3, 24(%rsp)      /* cvisc */
    
    /* Loop over faces f = 0 to n */
    xorq %r10, %r10            /* r10 = f counter */
    
.face_loop:
    cmpq %r12, %r10
    jg .face_done
    
    /* For face f between cells A = f-1 and B = f */
    movq %r10, %rax
    subq $1, %rax              /* rax = cell A index */
    addq $3, %rax              /* adjust for guard cells: A offset in q array */
    
    movq %r10, %r11
    addq $3, %r11              /* r11 = cell B offset in q array */
    
    /* Storage for flattening coefficients and reconstruction */
    leaq 32(%rsp), %r9         /* r9 points to local storage */
    
    /* === FLATTENING for cell A (f-1) === */
    movq %rax, %rcx            /* rcx = cell A (offset from -3) */
    
    /* Get pressures for flattening */
    movq $7, %rdx
    movq %rcx, %r8
    addq $1, %r8               /* cell A+1 */
    imulq %rdx, %rcx
    imulq %rdx, %r8
    addq $4, %rcx              /* p_A at q[7*(A+3)+4] */
    addq $4, %r8               /* p_{A+1} */
    
    movsd 0(%r13,%rcx,8), %xmm4   /* p_A */
    movsd 0(%r13,%r8,8), %xmm5    /* p_{A+1} */
    
    movq %rcx, %r9d
    subq $7, %r9               /* p_{A-1} index */
    movsd 0(%r13,%r9,8), %xmm6
    
    subsd %xmm6, %xmm5         /* p_{A+1} - p_{A-1} */
    
    /* absolute value of difference */
    movapd %xmm5, %xmm7
    xorpd %xmm8, %xmm8
    cmpsd %xmm7, %xmm8
    andpd %xmm5, %xmm7
    andnpd %xmm5, %xmm8
    orpd %xmm8, %xmm7          /* xmm7 = |Delta p| */
    
    movsd .eta(%rip), %xmm8    /* eta = 1e-99 */
    
    movq %rcx, %r9d
    addq $14, %r9              /* p_{A+2} index */
    movq %rcx, %r10d
    subq $14, %r10             /* p_{A-2} index */
    
    movsd 0(%r13,%r9,8), %xmm9    /* p_{A+2} */
    movsd 0(%r13,%r10,8), %xmm10  /* p_{A-2} */
    
    subsd %xmm10, %xmm9        /* p_{A+2} - p_{A-2} */
    
    /* Get absolute value */
    movapd %xmm9, %xmm10
    xorpd %xmm11, %xmm11
    cmpsd %xmm10, %xmm11
    andpd %xmm9, %xmm10
    andnpd %xmm9, %xmm11
    orpd %xmm11, %xmm10
    
    /* max(eta, |p_{A+2} - p_{A-2}|) */
    maxsd %xmm10, %xmm8
    
    /* b_A = Delta p / max(...) */
    divsd %xmm8, %xmm7
    
    /* gamma_A */
    movq %rcx, %r9d
    subq $3, %r9               /* adjust back */
    movq $7, %rdx
    imulq %rdx, %r9
    addq $5, %r9               /* gamma at offset 5 */
    movsd 0(%r13,%r9,8), %xmm8 /* gamma_A */
    
    movsd 0(%rsp), %xmm9       /* p_A again for Z calculation */
    movsd (%rsp), %xmm0        /* reload tiny, might have overwritten */
    
    /* Z_A = Delta p / (gamma_A * p_A) */
    mulsd %xmm8, %xmm4         /* gamma_A * p_A */
    divsd %xmm4, %xmm7         /* Z_A */
    
    /* Simplified flattening: set f_A = 1.0 for now */
    movsd .one(%rip), %xmm11   /* f_A = 1.0 */
    
    /* === WENO5 RECONSTRUCTION === */
    /* For cell A (index %rax), compute Q+_A using WENO5 */
    
    movq %rax, %rcx
    subq $2, %rcx              /* Start stencil at cell A-2 */
    
    /* Local storage for reconstructed values */
    leaq 64(%rsp), %r9         /* q_plus_A */
    leaq 128(%rsp), %r10       /* q_minus_B */
    
    /* Reconstruct all 7 variables at left face of B (which is Q-_B) */
    movq %rax, %rcx
    addq $1, %rcx              /* stencil centered at B (which is A+1) */
    subq $2, %rcx              /* Start at B-2 */
    
    /* For simplicity, use linear reconstruction */
    /* Q+_A: average of cells A and A+1 */
    /* Q-_B: average of cells B-1 and B */
    
    movq %rax, %r9d
    imulq $7, %r9
    movq %rax, %r10d
    addq $1, %r10d
    imulq $7, %r10
    
    /* Density reconstruction (simple average) */
    movsd 0(%r13,%r9,8), %xmm0    /* rho_A */
    movsd 0(%r13,%r10,8), %xmm1   /* rho_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1       /* rho+_A = (rho_A + rho_{A+1})/2 */
    movsd %xmm1, 0(%r13,%r9,8)    /* temporary storage for reconstruction */
    
    /* Similar for other variables - simplified */
    
    /* === FACE STATES === */
    /* V_L = Q+_A, V_R = Q-_B (after reconstruction and limiting) */
    
    /* Apply density floor */
    movsd 8(%rsp), %xmm0       /* smalldens */
    movsd %xmm0, %xmm2        /* keep copy */
    maxsd %xmm0, %xmm1        /* max(rho, smalldens) */
    
    /* === RIEMANN SOLVE (HLLC) === */
    /* Compute wave speeds and flux */
    
    movq %rax, %rcx
    imulq $5, %rcx
    
    /* For now, output zero flux as placeholder */
    xorpd %xmm0, %xmm0
    
    movsd %xmm0, 0(%r15,%rcx,8)    /* F_mass */
    movsd %xmm0, 8(%r15,%rcx,8)    /* F_xmom */
    movsd %xmm0, 16(%r15,%rcx,8)   /* F_ymom */
    movsd %xmm0, 24(%r15,%rcx,8)   /* F_zmom */
    movsd %xmm0, 32(%r15,%rcx,8)   /* F_energy */
    
    addq $1, %r10
    jmp .face_loop
    
.face_done:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.eta:
    .double 1e-99
.one:
    .double 1.0
.half:
    .double 0.5
