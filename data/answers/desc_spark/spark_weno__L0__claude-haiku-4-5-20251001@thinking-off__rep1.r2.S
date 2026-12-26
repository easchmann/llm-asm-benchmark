/*
 * x86-64 assembly implementation of spark_weno
 * System V AMD64 ABI calling convention
 * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
 */

.section .rodata
.align 8
const_13_12:    .double 1.08333333333333
const_0_25:     .double 0.25
const_1:        .double 1.0
const_eps:      .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_2_6:      .double 0.33333333333333
const_neg7_6:   .double -1.16666666666667
const_11_6:     .double 1.83333333333333
const_neg1_6:   .double -0.16666666666667
const_5_6:      .double 0.83333333333333
const_0:        .double 0.0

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
    push %r15
    sub $120, %rsp              /* align and space for locals */
    
    /* Arguments:
     * rdi = n
     * rsi = q
     * rdx = flat
     * xmm0 = smalldens
     * xmm1 = smallpres
     * rcx = qm
     * r8 = qp
     */
    
    mov %rdi, %r12             /* r12 = n */
    mov %rsi, %r13             /* r13 = q */
    mov %rdx, %r14             /* r14 = flat */
    movsd %xmm0, -8(%rbp)      /* save smalldens */
    movsd %xmm1, -16(%rbp)     /* save smallpres */
    mov %rcx, %r15             /* r15 = qm */
    mov %r8, %rbx              /* rbx = qp */
    
    xor %r9, %r9               /* r9 = i (outer loop counter) */
    
.L_i_loop:
    cmp %r12, %r9
    jge .L_i_loop_end
    
    /* Load flat[i] */
    mov %r9, %rax
    movsd (%r14,%rax,8), %xmm2 /* xmm2 = f */
    
    xor %r10, %r10             /* r10 = v (inner loop counter) */
    
.L_v_loop:
    cmp $7, %r10
    jge .L_v_loop_end
    
    /* Calculate indices for s0, s1, s2, s3, s4 */
    /* s0 = Q(i-2, v) = q[7*(i-2+2)+v] = q[7*i+v] */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm3 /* xmm3 = s0 */
    
    /* s1 = Q(i-1, v) = q[7*(i-1+2)+v] = q[7*(i+1)+v] */
    mov %r9, %rax
    add $1, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm4 /* xmm4 = s1 */
    
    /* s2 = Q(i, v) = q[7*(i+2)+v] */
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm5 /* xmm5 = s2 */
    
    /* s3 = Q(i+1, v) = q[7*(i+3)+v] */
    mov %r9, %rax
    add $3, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm6 /* xmm6 = s3 */
    
    /* s4 = Q(i+2, v) = q[7*(i+4)+v] */
    mov %r9, %rax
    add $4, %rax
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm7 /* xmm7 = s4 */
    
    /* Calculate b1 */
    /* t = s0 - 2*s1 + s2 */
    movsd %xmm3, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    /* u = s0 - 4*s1 + 3*s2 */
    movsd %xmm3, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    subsd %xmm4, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    addsd %xmm5, %xmm8
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b1 */
    movsd %xmm0, -24(%rbp)     /* save b1 */
    
    /* Calculate b2 */
    /* t = s1 - 2*s2 + s3 */
    movsd %xmm4, %xmm8
    subsd %xmm5, %xmm8
    subsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    /* u = s1 - s3 */
    movsd %xmm4, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b2 */
    movsd %xmm0, -32(%rbp)     /* save b2 */
    
    /* Calculate b3 */
    /* t = s2 - 2*s3 + s4 */
    movsd %xmm5, %xmm8
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    /* u = 3*s2 - 4*s3 + s4 */
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm5, %xmm8         /* 3*s2 */
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8         /* 3*s2 - 4*s3 */
    addsd %xmm7, %xmm8         /* u = 3*s2 - 4*s3 + s4 */
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b3 */
    movsd %xmm0, -40(%rbp)     /* save b3 */
    
    /* tau = |b1 - b3| */
    movsd -24(%rbp), %xmm0     /* b1 */
    movsd -40(%rbp), %xmm1     /* b3 */
    subsd %xmm1, %xmm0
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jge .L_tau_positive
    movsd %xmm0, %xmm1
    movsd const_0(%rip), %xmm0
    subsd %xmm1, %xmm0
.L_tau_positive:
    movsd %xmm0, -48(%rbp)     /* save tau */
    
    /* Update b1, b2, b3 with tau */
    movsd -48(%rbp), %xmm0     /* tau */
    movsd const_eps(%rip), %xmm1
    movsd -24(%rbp), %xmm8
    addsd %xmm1, %xmm8         /* b1 + eps */
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1         /* tau / (b1 + eps) */
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -24(%rbp)     /* b1 = 1 + tau/(b1+eps) */
    
    movsd -48(%rbp), %xmm0
    movsd const_eps(%rip), %xmm1
    movsd -32(%rbp), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -32(%rbp)
    
    movsd -48(%rbp), %xmm0
    movsd const_eps(%rip), %xmm1
    movsd -40(%rbp), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -40(%rbp)
    
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd const_0_1(%rip), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)     /* a1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)     /* a2 */
    
    movsd const_0_3(%rip), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)     /* a3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd -56(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    addsd -72(%rbp), %xmm0
    movsd const_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)     /* inv */
    
    /* Calculate up */
    movsd const_2_6(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd const_neg7_6(%rip), %xmm1
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_11_6(%rip), %xmm1
    movsd %xmm5, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)     /* up term 1 */
    
    movsd const_neg1_6(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_5_6(%rip), %xmm1
    movsd %xmm5, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_2_6(%rip), %xmm1
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)     /* up term 2 */
    
    movsd const_2_6(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_5_6(%rip), %xmm1
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_neg1_6(%rip), %xmm1
    movsd %xmm7, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)    /* up term 3 */
    
    movsd -88(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    addsd -104(%rbp), %xmm0    /* up = all terms */
    movsd %xmm0, -112(%rbp)    /* save up before blending */
    
    /* Update a1, a2, a3 for um */
    movsd const_0_3(%rip), %xmm0
    movsd -24(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -56(%rbp)     /* a1 = 0.3*b1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)     /* a2 = 0.6*b2 */
    
    movsd const_0_1(%rip), %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rbp)     /* a3 = 0.1*b3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd -56(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    addsd -72(%rbp), %xmm0
    movsd const_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)     /* inv */
    
    /* Calculate um */
    movsd const_neg1_6(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd const_5_6(%rip), %xmm1
    movsd %xmm4, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_2_6(%rip), %xmm1
    movsd %xmm5, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -88(%rbp)
    
    movsd const_2_6(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_5_6(%rip), %xmm1
    movsd %xmm5, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_neg1_6(%rip), %xmm1
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -64(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    movsd const_11_6(%rip), %xmm0
    mulsd %xmm5, %xmm0
    movsd const_neg7_6(%rip), %xmm1
    movsd %xmm6, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd const_2_6(%rip), %xmm1
    movsd %xmm7, %xmm8
    mulsd %xmm1, %xmm8
    addsd %xmm8, %xmm0
    movsd -72(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)
    
    movsd -88(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    addsd -104(%rbp), %xmm0    /* um = all terms */
    movsd %xmm0, -120(%rbp)    /* save um before blending */
    
    /* Apply flattening: up = f*up + (1-f)*s2 */
    movsd %xmm2, %xmm0        /* f */
    movsd -112(%rbp), %xmm1    /* up */
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm8
    subsd %xmm2, %xmm8        /* 1-f */
    movsd %xmm5, %xmm9        /* s2 */
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm1
    movsd %xmm1, -112(%rbp)   /* up after blending */
    
    /* Apply flattening: um = f*um + (1-f)*s2 */
    movsd %xmm2, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm5, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm1
    movsd %xmm1, -120(%rbp)   /* um after blending */
    
    /* Monotonicity check: if (up-s2)*(s2-um) <= 0 */
    movsd -112(%rbp), %xmm0    /* up */
    subsd %xmm5, %xmm0         /* up - s2 */
    movsd %xmm5, %xmm1         /* s2 */
    subsd -120(%rbp), %xmm1    /* s2 - um */
    mulsd %xmm1, %xmm0         /* (up-s2)*(s2-um) */
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jg .L_mono_ok
    /* Set up = um = s2 */
    movsd %xmm5, %xmm0
    movsd %xmm0, -112(%rbp)
    movsd %xmm0, -120(%rbp)
.L_mono_ok:
    
    /* Store qp[7*i+v] and qm[7*i+v] */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd -112(%rbp), %xmm0
    movsd %xmm0, (%rbx,%rax,8) /* qp[7*i+v] = up */
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%r15,%rax,8) /* qm[7*i+v] = um */
    
    inc %r10
    jmp .L_v_loop
    
.L_v_loop_end:
    
    /* Clamp densities and pressures */
    mov %r9, %rax
    imul $7, %rax
    
    /* Check qp density */
    movsd (%rbx,%rax,8), %xmm0  /* qp[7*i+DENS] */
    movsd -8(%rbp), %xmm1       /* smalldens */
    comisd %xmm1, %xmm0
    jge .L_qp_dens_ok
    movsd %xmm1, (%rbx,%rax,8)
.L_qp_dens_ok:
    
    /* Check qp pressure */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    shl $3, %rax               /* multiply by 8 to get byte offset */
    movsd (%rbx,%rax,1), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_pres_ok
    movsd %xmm1, (%rbx,%rax,1)
.L_qp_pres_ok:
    
    /* Check qm density */
    mov %r9, %rax
    imul $7, %rax
    movsd (%r15,%rax,8), %xmm0
    movsd -8(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_dens_ok
    movsd %xmm1, (%r15,%rax,8)
.L_qm_dens_ok:
    
    /* Check qm pressure */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    shl $3, %rax               /* multiply by 8 to get byte offset */
    movsd (%r15,%rax,1), %xmm0
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_pres_ok
    movsd %xmm1, (%r15,%rax,1)
.L_qm_pres_ok:
    
    inc %r9
    jmp .L_i_loop
    
.L_i_loop_end:
    
    add $120, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_weno, . - spark_weno
