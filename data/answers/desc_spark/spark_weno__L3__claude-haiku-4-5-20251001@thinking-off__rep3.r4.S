/*
 * x86-64 assembly implementation of spark_weno
 * void spark_weno(long n, const double *q, const double *flat, double smalldens, 
 *                 double smallpres, double *qm, double *qp)
 */

.section .rodata
.align 8
const_13_12: .double 1.08333333333333333
const_0_25: .double 0.25
const_1e_36: .double 1e-36
const_1_0: .double 1.0
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_2_0: .double 2.0
const_3_0: .double 3.0
const_4_0: .double 4.0
const_5_0: .double 5.0
const_6_0: .double 6.0
const_7_0: .double 7.0
const_11_0: .double 11.0
const_neg1: .double -1.0

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    sub $176, %rsp                  /* Maintain 16-byte alignment */
    
    /* Save arguments in non-volatile storage */
    mov %rdi, %r12                  /* r12 = n */
    mov %rsi, %r13                  /* r13 = q */
    mov %rdx, %r14                  /* r14 = flat */
    movsd %xmm0, -8(%rbp)           /* smalldens */
    movsd %xmm1, -16(%rbp)          /* smallpres */
    mov %rcx, %rbx                  /* rbx = qm */
    mov 16(%rbp), %r15              /* r15 = qp (7th arg from stack) */
    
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
    /* q layout: cells -2 to n+1, so cell at index j has base offset (j+2)*56 bytes */
    /* value v is at offset (j+2)*56 + v*8 bytes */
    
    /* s0 from cell i-2 */
    mov %r9, %rax
    add $0, %rax                    /* i-2+2 = i */
    imul $56, %rax                  /* (i)*56 */
    add %r10, %rax
    shl $3, %rax                    /* multiply by 8 */
    movsd (%r13,%rax), %xmm2        /* s0 */
    
    /* s1 from cell i-1 */
    mov %r9, %rax
    add $1, %rax                    /* i-1+2 = i+1 */
    imul $56, %rax                  /* (i+1)*56 */
    add %r10, %rax
    shl $3, %rax                    /* multiply by 8 */
    movsd (%r13,%rax), %xmm3        /* s1 */
    
    /* s2 from cell i */
    mov %r9, %rax
    add $2, %rax                    /* i+2 */
    imul $56, %rax                  /* (i+2)*56 */
    add %r10, %rax
    shl $3, %rax                    /* multiply by 8 */
    movsd (%r13,%rax), %xmm4        /* s2 */
    
    /* s3 from cell i+1 */
    mov %r9, %rax
    add $3, %rax                    /* i+1+2 = i+3 */
    imul $56, %rax                  /* (i+3)*56 */
    add %r10, %rax
    shl $3, %rax                    /* multiply by 8 */
    movsd (%r13,%rax), %xmm5        /* s3 */
    
    /* s4 from cell i+2 */
    mov %r9, %rax
    add $4, %rax                    /* i+2+2 = i+4 */
    imul $56, %rax                  /* (i+4)*56 */
    add %r10, %rax
    shl $3, %rax                    /* multiply by 8 */
    movsd (%r13,%rax), %xmm6        /* s4 */
    
    /* Compute smoothness measures b1, b2, b3 */
    /* b1 = 13/12 (s0 - 2 s1 + s2)^2 + 1/4 (s0 - 4 s1 + 3 s2)^2 */
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    addsd %xmm8, %xmm8             /* 2*s1 */
    subsd %xmm8, %xmm7             /* s0 - 2*s1 */
    addsd %xmm4, %xmm7             /* s0 - 2*s1 + s2 */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8             /* (s0 - 2*s1 + s2)^2 */
    movsd const_13_12(%rip), %xmm9
    mulsd %xmm9, %xmm8             /* 13/12 * ... */
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm9
    movsd const_4_0(%rip), %xmm11
    mulsd %xmm11, %xmm9            /* 4*s1 */
    subsd %xmm9, %xmm7             /* s0 - 4*s1 */
    movsd %xmm4, %xmm9
    movsd const_3_0(%rip), %xmm11
    mulsd %xmm11, %xmm9            /* 3*s2 */
    addsd %xmm9, %xmm7             /* s0 - 4*s1 + 3*s2 */
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9             /* (...)^2 */
    movsd const_0_25(%rip), %xmm11
    mulsd %xmm11, %xmm9            /* 1/4 * ... */
    addsd %xmm9, %xmm8             /* b1 */
    movsd %xmm8, -24(%rbp)
    
    /* b2 = 13/12 (s1 - 2 s2 + s3)^2 + 1/4 (s1 - s3)^2 */
    movsd %xmm3, %xmm7
    movsd %xmm4, %xmm8
    addsd %xmm8, %xmm8             /* 2*s2 */
    subsd %xmm8, %xmm7             /* s1 - 2*s2 */
    addsd %xmm5, %xmm7             /* s1 - 2*s2 + s3 */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_13_12(%rip), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd %xmm3, %xmm7
    subsd %xmm5, %xmm7             /* s1 - s3 */
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    movsd const_0_25(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm8             /* b2 */
    movsd %xmm8, -32(%rbp)
    
    /* b3 = 13/12 (s2 - 2 s3 + s4)^2 + 1/4 (3 s2 - 4 s3 + s4)^2 */
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8             /* 2*s3 */
    subsd %xmm8, %xmm7             /* s2 - 2*s3 */
    addsd %xmm6, %xmm7             /* s2 - 2*s3 + s4 */
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    movsd const_13_12(%rip), %xmm9
    mulsd %xmm9, %xmm8
    
    movsd %xmm4, %xmm7
    movsd const_3_0(%rip), %xmm9
    mulsd %xmm9, %xmm7             /* 3*s2 */
    movsd %xmm5, %xmm9
    movsd const_4_0(%rip), %xmm11
    mulsd %xmm11, %xmm9            /* 4*s3 */
    subsd %xmm9, %xmm7             /* 3*s2 - 4*s3 */
    addsd %xmm6, %xmm7             /* 3*s2 - 4*s3 + s4 */
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    movsd const_0_25(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm8             /* b3 */
    movsd %xmm8, -40(%rbp)
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8             /* wrong but try anyway */
    
    /* Get absolute value properly */
    movsd -24(%rbp), %xmm7
    movsd -40(%rbp), %xmm8
    subsd %xmm8, %xmm7
    xorpd %xmm8, %xmm8
    comisd %xmm7, %xmm8
    jbe .Ltau_positive
    movsd const_neg1(%rip), %xmm8
    mulsd %xmm8, %xmm7
.Ltau_positive:
    movsd %xmm7, -48(%rbp)          /* tau */
    
    /* c_k = 1 + tau / (b_k + 1e-36) */
    movsd const_1e_36(%rip), %xmm0
    movsd -24(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -56(%rbp)          /* c1 */
    
    movsd const_1e_36(%rip), %xmm0
    movsd -32(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -64(%rbp)          /* c2 */
    
    movsd const_1e_36(%rip), %xmm0
    movsd -40(%rbp), %xmm7
    addsd %xmm0, %xmm7
    movsd -48(%rbp), %xmm8
    divsd %xmm7, %xmm8
    movsd const_1_0(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, -72(%rbp)          /* c3 */
    
    /* Right face candidates */
    /* r0 = (2 s0 - 7 s1 + 11 s2)/6 */
    movsd const_2_0(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_7_0(%rip), %xmm7
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd const_11_0(%rip), %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -80(%rbp)          /* r0 */
    
    /* r1 = (-s1 + 5 s2 + 2 s3)/6 */
    movsd const_neg1(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_5_0(%rip), %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_2_0(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -88(%rbp)          /* r1 */
    
    /* r2 = (2 s2 + 5 s3 - s4)/6 */
    movsd const_2_0(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_5_0(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm6, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -96(%rbp)          /* r2 */
    
    /* Left face candidates */
    /* l0 = (-s0 + 5 s1 + 2 s2)/6 */
    movsd const_neg1(%rip), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_5_0(%rip), %xmm7
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_2_0(%rip), %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -104(%rbp)         /* l0 */
    
    /* l1 = (2 s1 + 5 s2 - s3)/6 */
    movsd const_2_0(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_5_0(%rip), %xmm7
    movsd %xmm4, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm5, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -112(%rbp)         /* l1 */
    
    /* l2 = (11 s2 - 7 s3 + 2 s4)/6 */
    movsd const_11_0(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8
    movsd const_7_0(%rip), %xmm7
    movsd %xmm5, %xmm9
    mulsd %xmm7, %xmm9
    subsd %xmm9, %xmm8
    movsd const_2_0(%rip), %xmm7
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    movsd const_6_0(%rip), %xmm7
    divsd %xmm7, %xmm8
    movsd %xmm8, -120(%rbp)         /* l2 */
    
    /* Compute weighted right face value */
    movsd -56(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm8
    mulsd %xmm8, %xmm7              /* 0.1*c1 */
    movsd -80(%rbp), %xmm8
    mulsd %xmm7, %xmm8              /* w1 * r0 */
    
    movsd -64(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.6*c2 */
    movsd -88(%rbp), %xmm9
    mulsd %xmm7, %xmm9              /* w2 * r1 */
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.3*c3 */
    movsd -96(%rbp), %xmm9
    mulsd %xmm7, %xmm9              /* w3 * r2 */
    addsd %xmm9, %xmm8
    
    /* Compute sum of weights */
    movsd -56(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm9
    mulsd %xmm9, %xmm7
    movsd -64(%rbp), %xmm9
    movsd const_0_6(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    movsd const_0_3(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm7              /* sum of weights */
    
    divsd %xmm7, %xmm8              /* qp_raw */
    movsd %xmm8, -128(%rbp)
    
    /* Compute weighted left face value */
    movsd -56(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm8
    mulsd %xmm8, %xmm7              /* 0.3*c1 */
    movsd -104(%rbp), %xmm8
    mulsd %xmm7, %xmm8              /* w1 * l0 */
    
    movsd -64(%rbp), %xmm7
    movsd const_0_6(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.6*c2 */
    movsd -112(%rbp), %xmm9
    mulsd %xmm7, %xmm9              /* w2 * l1 */
    addsd %xmm9, %xmm8
    
    movsd -72(%rbp), %xmm7
    movsd const_0_1(%rip), %xmm9
    mulsd %xmm9, %xmm7              /* 0.1*c3 */
    movsd -120(%rbp), %xmm9
    mulsd %xmm7, %xmm9              /* w3 * l2 */
    addsd %xmm9, %xmm8
    
    /* Compute sum of weights */
    movsd -56(%rbp), %xmm7
    movsd const_0_3(%rip), %xmm9
    mulsd %xmm9, %xmm7
    movsd -64(%rbp), %xmm9
    movsd const_0_6(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm7
    movsd -72(%rbp), %xmm9
    movsd const_0_1(%rip), %xmm11
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm7              /* sum of weights */
    
    divsd %xmm7, %xmm8              /* qm_raw */
    movsd %xmm8, -136(%rbp)
    
    /* Mix with cell value using flattening coefficient */
    mov %r9, %rax
    imul $8, %rax
    movsd (%r14,%rax), %xmm7        /* flat[i] */
    
    movsd -128(%rbp), %xmm8         /* qp_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd const_1_0(%rip), %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat)*s2 */
    addsd %xmm8, %xmm9              /* qp_mix */
    movsd %xmm9, -128(%rbp)
    
    movsd -136(%rbp), %xmm8         /* qm_raw */
    movsd %xmm7, %xmm9
    mulsd %xmm8, %xmm9
    movsd const_1_0(%rip), %xmm8
    subsd %xmm7, %xmm8
    mulsd %xmm4, %xmm8              /* (1-flat)*s2 */
    addsd %xmm8, %xmm9              /* qm_mix */
    movsd %xmm9, -136(%rbp)
    
    /* Check monotonicity: (right - s2) * (s2 - left) <= 0 */
    movsd -128(%rbp), %xmm7         /* qp */
    subsd %xmm4, %xmm7              /* qp - s2 */
    movsd %xmm4, %xmm8
    movsd -136(%rbp), %xmm9         /* qm */
    subsd %xmm9, %xmm8              /* s2 - qm */
    mulsd %xmm8, %xmm7              /* (qp - s2) * (s2 - qm) */
    
    xorpd %xmm8, %xmm8
    comisd %xmm7, %xmm8
    ja .Lset_cell
    
    /* Monotonicity satisfied */
    jmp .Lstore_faces
    
.Lset_cell:
    /* Monotonicity violated, use cell value */
    movsd %xmm4, -128(%rbp)         /* qp = s2 */
    movsd %xmm4, -136(%rbp)         /* qm = s2 */
    
.Lstore_faces:
    /* Store qm and qp */
    mov %r9, %rax
    imul $56, %rax                  /* i*7*8 */
    add %r10, %rax
    shl $3, %rax                    /* v*8 */
    
    movsd -136(%rbp), %xmm7
    movsd %xmm7, (%rbx,%rax)        /* qm[7*i+v] */
    
    movsd -128(%rbp), %xmm7
    movsd %xmm7, (%r15,%rax)        /* qp[7*i+v] */
    
    inc %r10
    jmp .Lvar_loop
    
.Lnext_cell:
    /* Apply density and pressure constraints */
    mov %r9, %rax
    imul $56, %rax                  /* i*7*8 */
    
    movsd -8(%rbp), %xmm0           /* smalldens */
    movsd -16(%rbp), %xmm1          /* smallpres */
    
    /* qm density (offset 0) */
    movsd (%rbx,%rax), %xmm7
    comisd %xmm0, %xmm7
    jae .Lqm_dens_ok
    movsd %xmm0, (%rbx,%rax)
.Lqm_dens_ok:
    
    /* qp density (offset 0) */
    movsd (%r15,%rax), %xmm7
    comisd %xmm0, %xmm7
    jae .Lqp_dens_ok
    movsd %xmm0, (%r15,%rax)
.Lqp_dens_ok:
    
    /* qm pressure (offset 32 = 4*8) */
    movsd 32(%rbx,%rax), %xmm7
    comisd %xmm1, %xmm7
    jae .Lqm_pres_ok
    movsd %xmm1, 32(%rbx,%rax)
.Lqm_pres_ok:
    
    /* qp pressure (offset 32 = 4*8) */
    movsd 32(%r15,%rax), %xmm7
    comisd %xmm1, %xmm7
    jae .Lqp_pres_ok
    movsd %xmm1, 32(%r15,%rax)
.Lqp_pres_ok:
    
    inc %r9
    jmp .Lcell_loop
    
.Ldone:
    add $176, %rsp
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
