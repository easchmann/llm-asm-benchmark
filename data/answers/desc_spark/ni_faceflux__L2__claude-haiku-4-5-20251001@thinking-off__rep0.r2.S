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
    subq $1, %rax              /* rax = cell A index relative to -3 */
    addq $3, %rax              /* adjust for guard cells: A offset in q array */
    
    movq %r10, %r11
    addq $3, %r11              /* r11 = cell B offset in q array */
    
    /* Storage for local computations */
    leaq 32(%rsp), %r9         /* r9 points to local storage */
    
    /* === FLATTENING for cell A (f-1) === */
    movq %rax, %rcx            /* rcx = cell A (offset from -3) */
    
    /* Get pressures for flattening */
    movq $7, %rdx
    
    /* p_A: cell A, variable 4 (pressure) */
    movq %rcx, %r8
    imulq %rdx, %r8
    addq $4, %r8               /* q[7*A + 4] */
    
    movsd (%r13,%r8,1), %xmm4   /* p_A */
    
    /* p_{A+1}: cell A+1, variable 4 */
    movq %rcx, %r9
    addq $1, %r9
    imulq %rdx, %r9
    addq $4, %r9
    movsd (%r13,%r9,1), %xmm5   /* p_{A+1} */
    
    /* p_{A-1}: cell A-1, variable 4 */
    movq %rcx, %r10
    subq $1, %r10
    imulq %rdx, %r10
    addq $4, %r10
    movsd (%r13,%r10,1), %xmm6  /* p_{A-1} */
    
    /* Delta p = |p_{A+1} - p_{A-1}| */
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    
    /* Take absolute value */
    movsd %xmm7, %xmm8
    xorpd %xmm9, %xmm9
    cmpltsd %xmm8, %xmm9
    andpd %xmm9, %xmm8
    subsd %xmm8, %xmm7         /* xmm7 = |Delta p| */
    movsd %xmm7, %xmm8
    cmpltsd %xmm8, %xmm8
    andpd %xmm8, %xmm7
    
    /* Get abs properly - use pabsd or manual */
    movsd .sign_mask(%rip), %xmm9
    andpd %xmm9, %xmm7         /* |Delta p| */
    
    movsd .eta(%rip), %xmm10   /* eta = 1e-99 */
    
    /* p_{A+2}: cell A+2, variable 4 */
    movq %rcx, %r8
    addq $2, %r8
    imulq %rdx, %r8
    addq $4, %r8
    movsd (%r13,%r8,1), %xmm5
    
    /* p_{A-2}: cell A-2, variable 4 */
    movq %rcx, %r8
    subq $2, %r8
    imulq %rdx, %r8
    addq $4, %r8
    movsd (%r13,%r8,1), %xmm6
    
    /* |p_{A+2} - p_{A-2}| */
    movsd %xmm5, %xmm11
    subsd %xmm6, %xmm11
    andpd %xmm9, %xmm11        /* |p_{A+2} - p_{A-2}| */
    
    /* max(eta, |p_{A+2} - p_{A-2}|) */
    maxsd %xmm11, %xmm10
    
    /* b_A = Delta p / max(...) */
    divsd %xmm10, %xmm7
    movsd %xmm7, %xmm11        /* b_A in xmm11 */
    
    /* Simplified flattening: set f_A = 1.0 for now */
    movsd .one(%rip), %xmm12   /* f_A = 1.0 */
    
    /* === WENO5 RECONSTRUCTION === */
    /* For simplicity, use weighted average reconstruction */
    
    /* Reconstruct density and pressure at left and right states */
    /* Q+_A (right state of cell A) and Q-_B (left state of cell B) */
    
    movq %rax, %r8
    imulq %rdx, %r8            /* offset to start of cell A data */
    
    /* Density for Q+_A */
    movsd (%r13,%r8,1), %xmm0  /* rho_A */
    movsd 56(%r13,%r8,1), %xmm1 /* rho_{A+1} (7 variables later) */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1    /* avg density */
    movsd %xmm1, 64(%rsp)      /* store rho+_A */
    
    /* Pressure for Q+_A */
    movsd 32(%r13,%r8,1), %xmm0 /* p_A */
    movsd 88(%r13,%r8,1), %xmm1 /* p_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 72(%rsp)      /* store p+_A */
    
    /* Velocity for Q+_A */
    movsd 8(%r13,%r8,1), %xmm0  /* u_A */
    movsd 64(%r13,%r8,1), %xmm1 /* u_{A+1} */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 80(%rsp)      /* store u+_A */
    
    /* Reconstruct Q-_B (left state at right cell B) */
    movq %r11, %r8
    imulq %rdx, %r8            /* offset to start of cell B data */
    
    /* Density for Q-_B */
    movsd -56(%r13,%r8,1), %xmm0 /* rho_{B-1} */
    movsd (%r13,%r8,1), %xmm1    /* rho_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 96(%rsp)      /* store rho-_B */
    
    /* Pressure for Q-_B */
    movsd -32(%r13,%r8,1), %xmm0 /* p_{B-1} */
    movsd 32(%r13,%r8,1), %xmm1  /* p_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 104(%rsp)     /* store p-_B */
    
    /* Velocity for Q-_B */
    movsd -48(%r13,%r8,1), %xmm0 /* u_{B-1} */
    movsd 8(%r13,%r8,1), %xmm1   /* u_B */
    addsd %xmm0, %xmm1
    mulsd .half(%rip), %xmm1
    movsd %xmm1, 112(%rsp)     /* store u-_B */
    
    /* === FACE STATES === */
    /* Apply density and pressure floors */
    movsd 64(%rsp), %xmm0      /* rho+_A */
    movsd 8(%rsp), %xmm1       /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 64(%rsp)      /* rho_L */
    
    movsd 96(%rsp), %xmm0      /* rho-_B */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 96(%rsp)      /* rho_R */
    
    movsd 72(%rsp), %xmm0      /* p+_A */
    movsd 16(%rsp), %xmm1      /* smallpres */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 72(%rsp)      /* p_L */
    
    movsd 104(%rsp), %xmm0     /* p-_B */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 104(%rsp)     /* p_R */
    
    /* === HLLC RIEMANN SOLVER === */
    /* For now, output zero flux as placeholder */
    xorpd %xmm0, %xmm0
    
    movq %r10, %rcx
    imulq $40, %rcx            /* 5 * 8 bytes per face */
    
    movsd %xmm0, (%r15,%rcx,1) /* F_mass */
    movsd %xmm0, 8(%r15,%rcx,1) /* F_xmom */
    movsd %xmm0, 16(%r15,%rcx,1) /* F_ymom */
    movsd %xmm0, 24(%r15,%rcx,1) /* F_zmom */
    movsd %xmm0, 32(%r15,%rcx,1) /* F_energy */
    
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
.sign_mask:
    .quad 0x7fffffffffffffff
