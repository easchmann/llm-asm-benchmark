/*
 * x86-64 assembly implementation of spark_weno
 * void spark_weno(long n, const double *q, const double *flat, double smalldens, 
 *                 double smallpres, double *qm, double *qp)
 * 
 * Arguments:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8 = qp
 */

.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    /* Save arguments */
    mov %rdi, %r12                  /* r12 = n */
    mov %rsi, %r13                  /* r13 = q */
    mov %rdx, %r14                  /* r14 = flat */
    movsd %xmm0, -8(%rbp)           /* smalldens on stack */
    movsd %xmm1, -16(%rbp)          /* smallpres on stack */
    mov %rcx, %r15                  /* r15 = qm */
    mov %r8, %rbx                   /* rbx = qp */
    
    xor %r9, %r9                    /* r9 = i (cell counter) */
    
.Lcell_loop:
    cmp %r9, %r12
    jle .Ldone
    
    /* Process 7 variables for cell i */
    xor %r10, %r10                  /* r10 = variable counter (0-6) */
    
.Lvar_loop:
    cmp $7, %r10
    jge .Lnext_cell
    
    /* Load 5 stencil values for this variable */
    /* s0 from cell i-2 */
    mov %r9, %rax
    sub $2, %rax
    add $2, %rax                    /* cell index (i-2+2) = i */
    imul $56, %rax                  /* 7*8 bytes per cell */
    add %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm2        /* s0 */
    
    /* s1 from cell i-1 */
    mov %r9, %rax
    sub $1, %rax
    add $2, %rax
    imul $56, %rax
    add %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm3        /* s1 */
    
    /* s2 from cell i */
    mov %r9, %rax
    add $2, %rax
    imul $56, %rax
    add %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm4        /* s2 */
    
    /* s3 from cell i+1 */
    mov %r9, %rax
    add $1, %rax
    add $2, %rax
    imul $56, %rax
    add %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm5        /* s3 */
    
    /* s4 from cell i+2 */
    mov %r9, %rax
    add $2, %rax
    add $2, %rax
    imul $56, %rax
    add %r10, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm6        /* s4 */
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    movsd %xmm2, %xmm7
    sub %xmm3, %xmm7
    sub %xmm3, %xmm7
    add %xmm4, %xmm7                /* s0 - 2*s1 + s2 */
    mulsd %xmm7, %xmm7
    movsd $13.0/12.0, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm2, %xmm8
    sub %xmm3, %xmm8
    sub %xmm3, %xmm8
    sub %xmm3, %xmm8
    sub %xmm3, %xmm8
    add %xmm4, %xmm8
    add %xmm4, %xmm8
    add %xmm4, %xmm8                /* s0 - 4*s1 + 3*s2 */
    mulsd %xmm8, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b1 */
    movsd %xmm7, -24(%rbp)
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd %xmm3, %xmm7
    sub %xmm4, %xmm7
    sub %xmm4, %xmm7
    add %xmm5, %xmm7                /* s1 - 2*s2 + s3 */
    mulsd %xmm7, %xmm7
    movsd $13.0/12.0, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm3, %xmm8
    sub %xmm5, %xmm8                /* s1 - s3 */
    mulsd %xmm8, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b2 */
    movsd %xmm7, -32(%rbp)
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    movsd %xmm4, %xmm7
    sub %xmm5, %xmm7
    sub %xmm5, %xmm7
    add %xmm6, %xmm7                /* s2 - 2*s3 + s4 */
    mulsd %xmm7, %xmm7
    movsd $13.0/12.0, %xmm8
    mulsd %xmm8, %xmm7
    
    movsd %xmm4, %xmm8
    add %xmm4, %xmm8
    add %xmm4, %xmm8
    sub %xmm5, %xmm8
    sub %xmm5, %xmm8
    sub %xmm5, %xmm8
    sub %xmm5, %xmm8
    add %xmm6, %xmm8                /* 3*s2 - 4*s3 + s4 */
    mulsd %xmm8, %xmm8
    movsd $0.25, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* b3 */
    movsd %xmm7, -40(%rbp)
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd $0.0, %xmm8
    comisd %xmm7, %xmm8
    jle .Ltau_pos
    negsd %xmm7
.Ltau_pos:
    movsd %xmm7, -48(%rbp)          /* tau */
    
    /* c_k = 1 + tau / (b_k + 1e-36) */
    movsd $1e-36, %xmm0
    movsd -24(%rbp), %xmm7
    addsd %xmm0, %xmm7              /* b1 + 1e-36 */
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd $1.0, %xmm7
    addsd %xmm8, %xmm7              /* c1 */
    movsd %xmm7, -56(%rbp)
    
    movsd $1e-36, %xmm0
    movsd -32(%rbp), %xmm7
    addsd %xmm0, %xmm7              /* b2 + 1e-36 */
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd $1.0, %xmm7
    addsd %xmm8, %xmm7              /* c2 */
    movsd %xmm7, -64(%rbp)
    
    movsd $1e-36, %xmm0
    movsd -40(%rbp), %xmm7
    addsd %xmm0, %xmm7              /* b3 + 1e-36 */
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd $1.0, %xmm7
    addsd %xmm8, %xmm7              /* c3 */
    movsd %xmm7, -72(%rbp)
    
    /* Right face candidates */
    /* r0 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd %xmm2, %xmm7
    add %xmm7, %xmm7
    movsd %xmm3, %xmm8
    imul $7, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    imul $11, %xmm8
    addsd %xmm8, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -80(%rbp)
    
    /* r1 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd %xmm3, %xmm7
    negsd %xmm7
    movsd %xmm4, %xmm8
    imul $5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm5, %xmm8
    add %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -88(%rbp)
    
    /* r2 = (2 s2 + 5 s3 - s4)/6 */
    movsd %xmm4, %xmm7
    add %xmm7, %xmm7
    movsd %xmm5, %xmm8
    imul $5, %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm6, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -96(%rbp)
    
    /* Left face candidates */
    /* l0 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd %xmm2, %xmm7
    negsd %xmm7
    movsd %xmm3, %xmm8
    imul $5, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    add %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -104(%rbp)
    
    /* l1 = (2 s1 + 5 s2 - s3)/6 */
    movsd %xmm3, %xmm7
    add %xmm7, %xmm7
    movsd %xmm4, %xmm8
    imul $5, %xmm8
    addsd %xmm8, %xmm7
    subsd %xmm5, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -112(%rbp)
    
    /* l2 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd %xmm4, %xmm7
    imul $11, %xmm7
    movsd %xmm5, %xmm8
    imul $7, %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    add %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd $6.0, %xmm8
    divsd %xmm8, %xmm7
    movsd %xmm7, -120(%rbp)
    
    /* Compute weighted right face value */
    movsd -56(%rbp), %xmm7          /* c1 */
    movsd $0.1, %xmm8
    mulsd %xmm8, %xmm7
    movsd -64(%rbp), %xmm8          /* c2 */
    movsd $0.6, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd -72(%rbp), %xmm8          /* c3 */
    movsd $0.3, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* sum of weights */
    movsd %xmm7, -128(%rbp)
    
    movsd -56(%rbp), %xmm7
    movsd $0.1, %xmm8
    mulsd %xmm8, %xmm7
    movsd -80(%rbp), %xmm8
    mulsd %xmm7, %xmm8              /* w1 * r0 */
    
    movsd -64(%rbp), %xmm7
    movsd $0.6, %xmm9
    mulsd %xmm9, %xmm7
    movsd -88(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8              /* + w2 * r1 */
    
    movsd -72(%rbp), %xmm7
    movsd $0.3, %xmm9
    mulsd %xmm9, %xmm7
    movsd -96(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8              /* + w3 * r2 */
    
    movsd -128(%rbp), %xmm7
    divsd %xmm7, %xmm8              /* qp_raw */
    movsd %xmm8, -128(%rbp)
    
    /* Compute weighted left face value */
    movsd -56(%rbp), %xmm7          /* c1 */
    movsd $0.3, %xmm8
    mulsd %xmm8, %xmm7
    movsd -64(%rbp), %xmm8          /* c2 */
    movsd $0.6, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movsd -72(%rbp), %xmm8          /* c3 */
    movsd $0.1, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7              /* sum of weights */
    movsd %xmm7, -120(%rbp)
    
    movsd -56(%rbp), %xmm7
    movsd $0.3, %xmm8
    mulsd %xmm8, %xmm7
    movsd -104(%rbp), %xmm8
    mulsd %xmm7, %xmm8              /* w1 * l0 */
    
    movsd -64(%rbp), %xmm7
    movsd $0.6, %xmm9
    mulsd %xmm9, %xmm7
    movsd -112(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8              /* + w2 * l1 */
    
    movsd -72(%rbp), %xmm7
    movsd $0.1, %xmm9
    mulsd %xmm9, %xmm7
    movsd -120(%rbp), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8              /* + w3 * l2 */
    
    movsd -120(%rbp), %xmm7
    divsd %xmm7, %xmm8              /* qm_raw */
    movsd %xmm8, -120(%rbp)
    
    /* Mix with cell value using flattening coefficient */
    mov %r9, %rax
    imul $8, %rax
    movsd (%r14,%rax), %xmm7        /* flat[i] */
    
    movsd -128(%rbp), %xmm8         /* qp_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd $1.0, %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat)*s2 */
    addsd %xmm8, %xmm9              /* qp_mix */
    movsd %xmm9, -128(%rbp)
    
    movsd -120(%rbp), %xmm8         /* qm_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd $1.0, %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat)*s2 */
    addsd %xmm8, %xmm9              /* qm_mix */
    movsd %xmm9, -120(%rbp)
    
    /* Check monotonicity: (right - s2) * (s2 - left) <= 0 */
    movsd -128(%rbp), %xmm7         /* qp */
    subsd %xmm4, %xmm7
    movsd %xmm4, %xmm8
    movsd -120(%rbp), %xmm9         /* qm */
    subsd %xmm9, %xmm8
    mulsd %xmm8, %xmm7              /* (qp - s2) * (s2 - qm) */
    
    movsd $0.0, %xmm8
    comisd %xmm7, %xmm8
    jle .Lset_cell
    
    /* Monotonicity violated, use cell value */
    movsd %xmm4, -128(%rbp)         /* qp = s2 */
    movsd %xmm4, -120(%rbp)         /* qm = s2 */
    
.Lset_cell:
    /* Store qm and qp */
    mov %r9, %rax
    imul $56, %rax
    add %r10, %rax
    imul $8, %rax
    
    movsd -120(%rbp), %xmm7
    movsd %xmm7, (%r15,%rax)        /* qm[7*i+v] */
    
    movsd -128(%rbp), %xmm7
    movsd %xmm7, (%rbx,%rax)        /* qp[7*i+v] */
    
    inc %r10
    jmp .Lvar_loop
    
.Lnext_cell:
    /* Apply density and pressure constraints */
    mov %r9, %rax
    imul $56, %rax
    
    /* Check and fix densities (variable 0) and pressures (variable 4) */
    movsd -8(%rbp), %xmm0           /* smalldens */
    movsd -16(%rbp), %xmm1          /* smallpres */
    
    /* qm density */
    movsd (%r15,%rax), %xmm7
    comisd %xmm0, %xmm7
    jge .Lqm_dens_ok
    movsd %xmm0, (%r15,%rax)
.Lqm_dens_ok:
    
    /* qp density */
    movsd (%rbx,%rax), %xmm7
    comisd %xmm0, %xmm7
    jge .Lqp_dens_ok
    movsd %xmm0, (%rbx,%rax)
.Lqp_dens_ok:
    
    /* qm pressure */
    movsd 32(%r15,%rax), %xmm7
    comisd %xmm1, %xmm7
    jge .Lqm_pres_ok
    movsd %xmm1, 32(%r15,%rax)
.Lqm_pres_ok:
    
    /* qp pressure */
    movsd 32(%rbx,%rax), %xmm7
    comisd %xmm1, %xmm7
    jge .Lqp_pres_ok
    movsd %xmm1, 32(%rbx,%rax)
.Lqp_pres_ok:
    
    inc %r9
    jmp .Lcell_loop
    
.Ldone:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
