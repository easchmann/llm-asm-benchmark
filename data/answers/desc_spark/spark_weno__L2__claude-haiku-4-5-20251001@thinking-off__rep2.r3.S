.globl spark_weno
.text

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp
    
    movq %rdi, %r12              /* r12 = n */
    movq %rsi, %r13              /* r13 = q */
    movq %rdx, %r14              /* r14 = flat */
    movsd %xmm0, -8(%rbp)        /* save smalldens */
    movsd %xmm1, -16(%rbp)       /* save smallpres */
    movq %rcx, %r15              /* r15 = qm */
    movq %r8, %rbx               /* rbx = qp */
    
    xorq %r9, %r9                /* r9 = cell index i */
    
.Lloop_cells:
    cmpq %r12, %r9
    jge .Ldone
    
    /* Process 7 variables for cell i */
    xorq %r10, %r10              /* r10 = variable index v */
    
.Lloop_vars:
    cmpq $7, %r10
    jge .Lnext_cell
    
    /* Base index for q: q[7*(i+2)+v] where v = r10 */
    movq %r9, %rax
    addq $2, %rax
    imulq $7, %rax
    addq %r10, %rax
    
    /* Load 5 consecutive values: q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2} */
    movsd -56(%r13,%rax,8), %xmm7   /* q_{i-2} */
    movsd -49(%r13,%rax,8), %xmm8   /* q_{i-1} */
    movsd -42(%r13,%rax,8), %xmm9   /* q_i */
    movsd -35(%r13,%rax,8), %xmm10  /* q_{i+1} */
    movsd -28(%r13,%rax,8), %xmm11  /* q_{i+2} */
    
    /* Save q values on stack (relative to rsp) */
    movsd %xmm7, -24(%rbp)      /* q_{i-2} */
    movsd %xmm8, -32(%rbp)      /* q_{i-1} */
    movsd %xmm9, -40(%rbp)      /* q_i */
    movsd %xmm10, -48(%rbp)     /* q_{i+1} */
    movsd %xmm11, -56(%rbp)     /* q_{i+2} */
    
    /* Compute smoothness indicators */
    
    /* beta1 = 13/12 (q_{i-2} - 2 q_{i-1} + q_i)^2 + 1/4 (q_{i-2} - 4 q_{i-1} + 3 q_i)^2 */
    movsd -24(%rbp), %xmm0       /* q_{i-2} */
    movsd -32(%rbp), %xmm1       /* q_{i-1} */
    movsd -40(%rbp), %xmm2       /* q_i */
    
    movsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm4, %xmm4          /* 2*q_{i-1} */
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3          /* q_{i-2} - 2*q_{i-1} + q_i */
    mulsd %xmm3, %xmm3
    movsd .LC1(%rip), %xmm4     /* 13/12 */
    mulsd %xmm4, %xmm3
    
    movsd -24(%rbp), %xmm0      /* q_{i-2} */
    movsd -32(%rbp), %xmm1      /* q_{i-1} */
    movsd -40(%rbp), %xmm2      /* q_i */
    movsd %xmm0, %xmm4
    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm5          /* 4*q_{i-1} */
    subsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm5
    addsd %xmm5, %xmm4          /* q_{i-2} - 4*q_{i-1} + 3*q_i */
    mulsd %xmm4, %xmm4
    movsd .LC2(%rip), %xmm5     /* 0.25 */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3          /* beta1 */
    movsd %xmm3, -64(%rbp)
    
    /* beta2 = 13/12 (q_{i-1} - 2 q_i + q_{i+1})^2 + 1/4 (q_{i-1} - q_{i+1})^2 */
    movsd -32(%rbp), %xmm0      /* q_{i-1} */
    movsd -40(%rbp), %xmm1      /* q_i */
    movsd -48(%rbp), %xmm2      /* q_{i+1} */
    
    movsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm4, %xmm4          /* 2*q_i */
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3          /* q_{i-1} - 2*q_i + q_{i+1} */
    mulsd %xmm3, %xmm3
    movsd .LC1(%rip), %xmm4     /* 13/12 */
    mulsd %xmm4, %xmm3
    
    movsd -32(%rbp), %xmm4      /* q_{i-1} */
    movsd -48(%rbp), %xmm5      /* q_{i+1} */
    subsd %xmm5, %xmm4          /* q_{i-1} - q_{i+1} */
    mulsd %xmm4, %xmm4
    movsd .LC2(%rip), %xmm5     /* 0.25 */
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3          /* beta2 */
    movsd %xmm3, -72(%rbp)
    
    /* beta3 = 13/12 (q_i - 2 q_{i+1} + q_{i+2})^2 + 1/4 (3 q_i - 4 q_{i+1} + q_{i+2})^2 */
    movsd -40(%rbp), %xmm0      /* q_i */
    movsd -48(%rbp), %xmm1      /* q_{i+1} */
    movsd -56(%rbp), %xmm2      /* q_{i+2} */
    
    movsd %xmm0, %xmm3
    movsd %xmm1, %xmm4
    addsd %xmm4, %xmm4          /* 2*q_{i+1} */
    subsd %xmm4, %xmm3
    addsd %xmm2, %xmm3          /* q_i - 2*q_{i+1} + q_{i+2} */
    mulsd %xmm3, %xmm3
    movsd .LC1(%rip), %xmm4     /* 13/12 */
    mulsd %xmm4, %xmm3
    
    movsd -40(%rbp), %xmm4      /* q_i */
    movsd -48(%rbp), %xmm5      /* q_{i+1} */
    movsd %xmm4, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm4, %xmm6          /* 3*q_i */
    subsd %xmm5, %xmm6
    subsd %xmm5, %xmm6
    subsd %xmm5, %xmm6
    subsd %xmm5, %xmm6          /* 3*q_i - 4*q_{i+1} */
    movsd -56(%rbp), %xmm5      /* q_{i+2} */
    addsd %xmm5, %xmm6          /* 3*q_i - 4*q_{i+1} + q_{i+2} */
    mulsd %xmm6, %xmm6
    movsd .LC2(%rip), %xmm5     /* 0.25 */
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3          /* beta3 */
    movsd %xmm3, -80(%rbp)
    
    /* tau5 = |beta1 - beta3| */
    movsd -64(%rbp), %xmm0      /* beta1 */
    movsd -80(%rbp), %xmm1      /* beta3 */
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jge .Ltau5_pos
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    movsd %xmm3, %xmm0
.Ltau5_pos:
    movsd %xmm0, -88(%rbp)       /* tau5 */
    
    /* Compute P candidates for right face */
    /* P1 = (1/3)*q_{i-2} - (7/6)*q_{i-1} + (11/6)*q_i */
    movsd -24(%rbp), %xmm0       /* q_{i-2} */
    movsd -32(%rbp), %xmm1       /* q_{i-1} */
    movsd -40(%rbp), %xmm2       /* q_i */
    
    movsd %xmm0, %xmm3
    movsd .LC3(%rip), %xmm4      /* 1/3 */
    mulsd %xmm4, %xmm3
    movsd %xmm1, %xmm5
    movsd .LC4(%rip), %xmm6      /* 7/6 */
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm3
    movsd %xmm2, %xmm5
    movsd .LC5(%rip), %xmm6      /* 11/6 */
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3           /* P1 */
    movsd %xmm3, -96(%rbp)
    
    /* P2 = -(1/6)*q_{i-1} + (5/6)*q_i + (1/3)*q_{i+1} */
    movsd -32(%rbp), %xmm1       /* q_{i-1} */
    movsd -40(%rbp), %xmm2       /* q_i */
    movsd -48(%rbp), %xmm3       /* q_{i+1} */
    
    movsd %xmm1, %xmm4
    movsd .LC7(%rip), %xmm5      /* 1/6 */
    mulsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    movsd .LC8(%rip), %xmm6      /* 5/6 */
    mulsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm3, %xmm4
    movsd .LC3(%rip), %xmm6      /* 1/3 */
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm5           /* P2 */
    movsd %xmm5, -104(%rbp)
    
    /* P3 = (1/3)*q_i + (5/6)*q_{i+1} - (1/6)*q_{i+2} */
    movsd -40(%rbp), %xmm2       /* q_i */
    movsd -48(%rbp), %xmm3       /* q_{i+1} */
    movsd -56(%rbp), %xmm4       /* q_{i+2} */
    
    movsd %xmm2, %xmm5
    movsd .LC3(%rip), %xmm6      /* 1/3 */
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd .LC8(%rip), %xmm7      /* 5/6 */
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    movsd .LC7(%rip), %xmm7      /* 1/6 */
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5           /* P3 */
    movsd %xmm5, -112(%rbp)
    
    /* Compute M candidates for left face */
    /* M1 = -(1/6)*q_{i-2} + (5/6)*q_{i-1} + (1/3)*q_i */
    movsd -24(%rbp), %xmm0       /* q_{i-2} */
    movsd -32(%rbp), %xmm1       /* q_{i-1} */
    movsd -40(%rbp), %xmm2       /* q_i */
    
    movsd %xmm0, %xmm3
    movsd .LC7(%rip), %xmm4      /* 1/6 */
    mulsd %xmm4, %xmm3
    movsd %xmm1, %xmm4
    movsd .LC8(%rip), %xmm5      /* 5/6 */
    mulsd %xmm5, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm2, %xmm3
    movsd .LC3(%rip), %xmm5      /* 1/3 */
    mulsd %xmm5, %xmm3
    addsd %xmm3, %xmm4           /* M1 */
    movsd %xmm4, -120(%rbp)
    
    /* M2 = (1/3)*q_{i-1} + (5/6)*q_i - (1/6)*q_{i+1} */
    movsd -32(%rbp), %xmm1       /* q_{i-1} */
    movsd -40(%rbp), %xmm2       /* q_i */
    movsd -48(%rbp), %xmm3       /* q_{i+1} */
    
    movsd %xmm1, %xmm4
    movsd .LC3(%rip), %xmm5      /* 1/3 */
    mulsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    movsd .LC8(%rip), %xmm6      /* 5/6 */
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm3, %xmm5
    movsd .LC7(%rip), %xmm6      /* 1/6 */
    mulsd %xmm6, %xmm5
    subsd %xmm5, %xmm4           /* M2 */
    movsd %xmm4, -128(%rbp)
    
    /* M3 = (11/6)*q_i - (7/6)*q_{i+1} + (1/3)*q_{i+2} */
    movsd -40(%rbp), %xmm2       /* q_i */
    movsd -48(%rbp), %xmm3       /* q_{i+1} */
    movsd -56(%rbp), %xmm4       /* q_{i+2} */
    
    movsd %xmm2, %xmm5
    movsd .LC5(%rip), %xmm6      /* 11/6 */
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    movsd .LC4(%rip), %xmm7      /* 7/6 */
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    movsd .LC3(%rip), %xmm7      /* 1/3 */
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5           /* M3 */
    movsd %xmm5, -136(%rbp)
    
    /* Compute weights for right face */
    movsd .LC9(%rip), %xmm0      /* eps = 1e-36 */
    
    /* alpha+_1 with gamma+ = 0.1 */
    movsd -64(%rbp), %xmm1       /* beta1 */
    addsd %xmm0, %xmm1           /* beta1 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta1+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta1+eps) */
    movsd .LC11(%rip), %xmm5     /* gamma+ = 0.1 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -144(%rbp)      /* alpha+_1 */
    
    /* alpha+_2 with gamma+ = 0.6 */
    movsd -72(%rbp), %xmm1       /* beta2 */
    addsd %xmm0, %xmm1           /* beta2 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta2+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta2+eps) */
    movsd .LC12(%rip), %xmm5     /* gamma+ = 0.6 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -152(%rbp)      /* alpha+_2 */
    
    /* alpha+_3 with gamma+ = 0.3 */
    movsd -80(%rbp), %xmm1       /* beta3 */
    addsd %xmm0, %xmm1           /* beta3 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta3+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta3+eps) */
    movsd .LC13(%rip), %xmm5     /* gamma+ = 0.3 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -160(%rbp)      /* alpha+_3 */
    
    /* Sum alpha+ */
    movsd -144(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -160(%rbp), %xmm2
    addsd %xmm2, %xmm1           /* sum_alpha+ */
    movsd %xmm1, -168(%rbp)
    
    /* Compute u+ */
    movsd -96(%rbp), %xmm1       /* P1 */
    movsd -144(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -104(%rbp), %xmm2      /* P2 */
    movsd -152(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2      /* P3 */
    movsd -160(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1           /* weighted sum */
    movsd -168(%rbp), %xmm2      /* sum_alpha+ */
    divsd %xmm2, %xmm1           /* u+ weighted */
    
    movsd (%r14,%r9,8), %xmm2    /* flat[i] */
    movsd .LC10(%rip), %xmm3     /* 1.0 */
    subsd %xmm2, %xmm3           /* 1 - f */
    movsd -40(%rbp), %xmm4       /* q_i */
    movsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5           /* (1-f)*q_i */
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3           /* f * weighted_sum */
    addsd %xmm5, %xmm3           /* u+ = f*sum + (1-f)*q_i */
    movsd %xmm3, -176(%rbp)      /* save u+ */
    
    /* Compute weights for left face */
    movsd .LC9(%rip), %xmm0      /* eps = 1e-36 */
    
    /* alpha-_1 with gamma- = 0.3 */
    movsd -64(%rbp), %xmm1       /* beta1 */
    addsd %xmm0, %xmm1           /* beta1 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta1+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta1+eps) */
    movsd .LC13(%rip), %xmm5     /* gamma- = 0.3 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -184(%rbp)      /* alpha-_1 */
    
    /* alpha-_2 with gamma- = 0.6 */
    movsd -72(%rbp), %xmm1       /* beta2 */
    addsd %xmm0, %xmm1           /* beta2 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta2+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta2+eps) */
    movsd .LC12(%rip), %xmm5     /* gamma- = 0.6 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -192(%rbp)      /* alpha-_2 */
    
    /* alpha-_3 with gamma- = 0.1 */
    movsd -80(%rbp), %xmm1       /* beta3 */
    addsd %xmm0, %xmm1           /* beta3 + eps */
    movsd -88(%rbp), %xmm2       /* tau5 */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3           /* tau5/(beta3+eps) */
    movsd .LC10(%rip), %xmm4     /* 1.0 */
    addsd %xmm3, %xmm4           /* 1 + tau5/(beta3+eps) */
    movsd .LC11(%rip), %xmm5     /* gamma- = 0.1 */
    mulsd %xmm5, %xmm4
    movsd %xmm4, -200(%rbp)      /* alpha-_3 */
    
    /* Sum alpha- */
    movsd -184(%rbp), %xmm1
    movsd -192(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd -200(%rbp), %xmm2
    addsd %xmm2, %xmm1           /* sum_alpha- */
    movsd %xmm1, -208(%rbp)
    
    /* Compute u- */
    movsd -120(%rbp), %xmm1      /* M1 */
    movsd -184(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -128(%rbp), %xmm2      /* M2 */
    movsd -192(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    movsd -136(%rbp), %xmm2      /* M3 */
    movsd -200(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1           /* weighted sum */
    movsd -208(%rbp), %xmm2      /* sum_alpha- */
    divsd %xmm2, %xmm1           /* u- weighted */
    
    movsd (%r14,%r9,8), %xmm2    /* flat[i] */
    movsd .LC10(%rip), %xmm3     /* 1.0 */
    subsd %xmm2, %xmm3           /* 1 - f */
    movsd -40(%rbp), %xmm4       /* q_i */
    movsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5           /* (1-f)*q_i */
    movsd %xmm1, %xmm3
    mulsd %xmm2, %xmm3           /* f * weighted_sum */
    addsd %xmm5, %xmm3           /* u- = f*sum + (1-f)*q_i */
    movsd %xmm3, -216(%rbp)      /* save u- */
    
    /* Check monotonicity: if (u+ - q_i)(q_i - u-) <= 0, set u+ = u- = q_i */
    movsd -176(%rbp), %xmm1      /* u+ */
    movsd -40(%rbp), %xmm2       /* q_i */
    subsd %xmm2, %xmm1           /* u+ - q_i */
    movsd -40(%rbp), %xmm2       /* q_i */
    movsd -216(%rbp), %xmm3      /* u- */
    subsd %xmm3, %xmm2           /* q_i - u- */
    mulsd %xmm2, %xmm1           /* product */
    
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jg .Lno_limit
    movsd -40(%rbp), %xmm1       /* q_i */
    movsd %xmm1, -176(%rbp)      /* u+ = q_i */
    movsd %xmm1, -216(%rbp)      /* u- = q_i */
    
.Lno_limit:
    /* Store results in output arrays */
    movq %r9, %rax
    imulq $7, %rax
    addq %r10, %rax
    
    movsd -176(%rbp), %xmm1      /* u+ */
    movsd %xmm1, (%rbx,%rax,8)   /* qp[7*i+v] = u+ */
    movsd -216(%rbp), %xmm1      /* u- */
    movsd %xmm1, (%r15,%rax,8)   /* qm[7*i+v] = u- */
    
    incq %r10
    jmp .Lloop_vars
    
.Lnext_cell:
    incq %r9
    jmp .Lloop_cells
    
.Ldone:
    /* Apply density and pressure floors to output */
    xorq %r9, %r9
    
.Lloop_floor:
    cmpq %r12, %r9
    jge .Lexit
    
    movq %r9, %rax
    imulq $7, %rax
    
    /* qm: apply floor to density (offset 0) */
    movsd (%r15,%rax,8), %xmm1
    movsd -8(%rbp), %xmm2       /* smalldens */
    maxsd %xmm2, %xmm1
    movsd %xmm1, (%r15,%rax,8)
    
    /* qm: apply floor to pressure (offset 32 = 4*8) */
    movsd 32(%r15,%rax,8), %xmm1
    movsd -16(%rbp), %xmm2      /* smallpres */
    maxsd %xmm2, %xmm1
    movsd %xmm1, 32(%r15,%rax,8)
    
    /* qp: apply floor to density (offset 0) */
    movsd (%rbx,%rax,8), %xmm1
    movsd -8(%rbp), %xmm2       /* smalldens */
    maxsd %xmm2, %xmm1
    movsd %xmm1, (%rbx,%rax,8)
    
    /* qp: apply floor to pressure (offset 32 = 4*8) */
    movsd 32(%rbx,%rax,8), %xmm1
    movsd -16(%rbp), %xmm2      /* smallpres */
    maxsd %xmm2, %xmm1
    movsd %xmm1, 32(%rbx,%rax,8)
    
    incq %r9
    jmp .Lloop_floor
    
.Lexit:
    addq $256, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
.LC1: .double 1.083333333333333   /* 13/12 */
.LC2: .double 0.25                 /* 1/4 */
.LC3: .double 0.333333333333333    /* 1/3 */
.LC4: .double 1.166666666666667    /* 7/6 */
.LC5: .double 1.833333333333333    /* 11/6 */
.LC7: .double 0.166666666666667    /* 1/6 */
.LC8: .double 0.833333333333333    /* 5/6 */
.LC9: .double 1e-36                /* eps */
.LC10: .double 1.0
.LC11: .double 0.1
.LC12: .double 0.6
.LC13: .double 0.3
