/*
 * x86-64 assembly implementation of spark_weno
 * System V AMD64 ABI calling convention
 * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
 */

.section .rodata
.align 8
const_13_12:    .double 13.0/12.0
const_0_25:     .double 0.25
const_1:        .double 1.0
const_eps:      .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_2_6:      .double 2.0/6.0
const_neg7_6:   .double -7.0/6.0
const_11_6:     .double 11.0/6.0
const_neg1_6:   .double -1.0/6.0
const_5_6:      .double 5.0/6.0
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
    sub $8, %rsp               /* align to 16 bytes */
    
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
    movsd %xmm0, %xmm10        /* xmm10 = smalldens */
    movsd %xmm1, %xmm11        /* xmm11 = smallpres */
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
    mov %r9, %rax
    sub $2, %rax               /* i-2 */
    add $2, %rax               /* (i-2)+G = i */
    imul $7, %rax
    add %r10, %rax             /* offset for Q(i-2, v) */
    movsd (%r13,%rax,8), %xmm3 /* xmm3 = s0 */
    
    mov %r9, %rax
    sub $1, %rax               /* i-1 */
    add $2, %rax               /* (i-1)+G = i+1 */
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm4 /* xmm4 = s1 */
    
    mov %r9, %rax
    add $2, %rax               /* i+G = i+2 */
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm5 /* xmm5 = s2 */
    
    mov %r9, %rax
    add $1, %rax               /* i+1 */
    add $2, %rax               /* (i+1)+G = i+3 */
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm6 /* xmm6 = s3 */
    
    mov %r9, %rax
    add $2, %rax               /* i+2 */
    add $2, %rax               /* (i+2)+G = i+4 */
    imul $7, %rax
    add %r10, %rax
    movsd (%r13,%rax,8), %xmm7 /* xmm7 = s4 */
    
    /* Calculate b1 */
    movsd %xmm3, %xmm8
    sub %xmm4, %xmm8
    sub %xmm4, %xmm8
    add %xmm5, %xmm8           /* t = s0 - 2*s1 + s2 */
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    movsd %xmm3, %xmm8
    sub %xmm4, %xmm8
    sub %xmm4, %xmm8
    sub %xmm4, %xmm8
    add %xmm5, %xmm8
    add %xmm5, %xmm8
    add %xmm5, %xmm8           /* u = s0 - 4*s1 + 3*s2 */
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd const_0_25(%rip), %xmm1
    movsd %xmm9, %xmm0_save
    mulsd %xmm0, %xmm0_save    /* was 9 * 13/12 */
    movsd const_13_12(%rip), %xmm0
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b1 */
    movsd %xmm0, -8(%rsp)      /* save b1 */
    
    /* Calculate b2 */
    movsd %xmm4, %xmm8
    sub %xmm5, %xmm8
    sub %xmm5, %xmm8
    add %xmm6, %xmm8           /* t = s1 - 2*s2 + s3 */
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    movsd %xmm4, %xmm8
    sub %xmm6, %xmm8           /* u = s1 - s3 */
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b2 */
    movsd %xmm0, -16(%rsp)     /* save b2 */
    
    /* Calculate b3 */
    movsd %xmm5, %xmm8
    sub %xmm6, %xmm8
    sub %xmm6, %xmm8
    add %xmm7, %xmm8           /* t = s2 - 2*s3 + s4 */
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9        /* t*t */
    
    movsd %xmm5, %xmm8
    imul $3, %rax
    movsd %xmm5, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm8
    sub %xmm6, %xmm8
    sub %xmm6, %xmm8
    sub %xmm6, %xmm8
    sub %xmm6, %xmm8
    add %xmm7, %xmm8           /* u = 3*s2 - 4*s3 + s4 */
    movsd %xmm8, %xmm8
    mulsd %xmm8, %xmm8        /* u*u */
    
    movsd const_13_12(%rip), %xmm0
    movsd const_0_25(%rip), %xmm1
    mulsd %xmm9, %xmm0         /* t*t * 13/12 */
    mulsd %xmm1, %xmm8         /* u*u * 0.25 */
    addsd %xmm8, %xmm0         /* b3 */
    movsd %xmm0, -24(%rsp)     /* save b3 */
    
    /* tau = |b1 - b3| */
    movsd -8(%rsp), %xmm0      /* b1 */
    movsd -24(%rsp), %xmm1     /* b3 */
    subsd %xmm1, %xmm0
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jge .L_tau_positive
    movsd %xmm0, %xmm1
    movsd const_0(%rip), %xmm0
    subsd %xmm1, %xmm0
.L_tau_positive:
    movsd %xmm0, -32(%rsp)     /* save tau */
    
    /* Update b1, b2, b3 with tau */
    movsd -32(%rsp), %xmm0     /* tau */
    movsd const_eps(%rip), %xmm1
    movsd -8(%rsp), %xmm8
    addsd %xmm1, %xmm8         /* b1 + eps */
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1         /* tau / (b1 + eps) */
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -8(%rsp)      /* b1 = 1 + tau/(b1+eps) */
    
    movsd -32(%rsp), %xmm0
    movsd const_eps(%rip), %xmm1
    movsd -16(%rsp), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -16(%rsp)
    
    movsd -32(%rsp), %xmm0
    movsd const_eps(%rip), %xmm1
    movsd -24(%rsp), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm0, %xmm1
    divsd %xmm8, %xmm1
    movsd const_1(%rip), %xmm8
    addsd %xmm1, %xmm8
    movsd %xmm8, -24(%rsp)
    
    /* a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3 */
    movsd const_0_1(%rip), %xmm0
    movsd -8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -40(%rsp)     /* a1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd -16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -48(%rsp)     /* a2 */
    
    movsd const_0_3(%rip), %xmm0
    movsd -24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -56(%rsp)     /* a3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd -40(%rsp), %xmm0
    addsd -48(%rsp), %xmm0
    addsd -56(%rsp), %xmm0
    movsd const_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -64(%rsp)     /* inv */
    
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
    movsd -40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rsp)     /* up term 1 */
    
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
    movsd -48(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -80(%rsp)     /* up term 2 */
    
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
    movsd -56(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -88(%rsp)     /* up term 3 */
    
    movsd -72(%rsp), %xmm0
    addsd -80(%rsp), %xmm0
    addsd -88(%rsp), %xmm0     /* up = all terms */
    movsd %xmm0, -96(%rsp)     /* save up before blending */
    
    /* Update a1, a2, a3 for um */
    movsd const_0_3(%rip), %xmm0
    movsd -8(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -40(%rsp)     /* a1 = 0.3*b1 */
    
    movsd const_0_6(%rip), %xmm0
    movsd -16(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -48(%rsp)     /* a2 = 0.6*b2 */
    
    movsd const_0_1(%rip), %xmm0
    movsd -24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -56(%rsp)     /* a3 = 0.1*b3 */
    
    /* inv = 1 / (a1 + a2 + a3) */
    movsd -40(%rsp), %xmm0
    addsd -48(%rsp), %xmm0
    addsd -56(%rsp), %xmm0
    movsd const_1(%rip), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -64(%rsp)     /* inv */
    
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
    movsd -40(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -72(%rsp)
    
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
    movsd -48(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -80(%rsp)
    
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
    movsd -56(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -64(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -88(%rsp)
    
    movsd -72(%rsp), %xmm0
    addsd -80(%rsp), %xmm0
    addsd -88(%rsp), %xmm0     /* um = all terms */
    movsd %xmm0, -104(%rsp)    /* save um before blending */
    
    /* Apply flattening: up = f*up + (1-f)*s2 */
    movsd %xmm2, %xmm0        /* f */
    movsd -96(%rsp), %xmm1    /* up */
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm8
    subsd %xmm2, %xmm8        /* 1-f */
    movsd %xmm5, %xmm9        /* s2 */
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm1
    movsd %xmm1, -96(%rsp)    /* up after blending */
    
    /* Apply flattening: um = f*um + (1-f)*s2 */
    movsd %xmm2, %xmm0
    movsd -104(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm8
    subsd %xmm2, %xmm8
    movsd %xmm5, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm1
    movsd %xmm1, -104(%rsp)   /* um after blending */
    
    /* Monotonicity check: if (up-s2)*(s2-um) <= 0 */
    movsd -96(%rsp), %xmm0    /* up */
    subsd %xmm5, %xmm0        /* up - s2 */
    movsd %xmm5, %xmm1        /* s2 */
    subsd -104(%rsp), %xmm1   /* s2 - um */
    mulsd %xmm1, %xmm0        /* (up-s2)*(s2-um) */
    movsd const_0(%rip), %xmm8
    comisd %xmm8, %xmm0
    jg .L_mono_ok
    /* Set up = um = s2 */
    movsd %xmm5, %xmm0
    movsd %xmm0, -96(%rsp)
    movsd %xmm0, -104(%rsp)
.L_mono_ok:
    
    /* Store qp[7*i+v] and qm[7*i+v] */
    mov %r9, %rax
    imul $7, %rax
    add %r10, %rax
    movsd -96(%rsp), %xmm0
    movsd %xmm0, (%rbx,%rax,8) /* qp[7*i+v] = up */
    movsd -104(%rsp), %xmm0
    movsd %xmm0, (%r15,%rax,8) /* qm[7*i+v] = um */
    
    inc %r10
    jmp .L_v_loop
    
.L_v_loop_end:
    
    /* Clamp densities and pressures */
    mov %r9, %rax
    imul $7, %rax
    
    /* Check qp density */
    movsd (%rbx,%rax,8), %xmm0 /* qp[7*i+DENS] */
    movsd %xmm10, %xmm1        /* smalldens */
    comisd %xmm1, %xmm0
    jge .L_qp_dens_ok
    movsd %xmm1, (%rbx,%rax,8)
.L_qp_dens_ok:
    
    /* Check qp pressure */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rbx,%rax,8), %xmm0
    movsd %xmm11, %xmm1
    comisd %xmm1, %xmm0
    jge .L_qp_pres_ok
    movsd %xmm1, (%rbx,%rax,8)
.L_qp_pres_ok:
    
    /* Check qm density */
    mov %r9, %rax
    imul $7, %rax
    movsd (%r15,%rax,8), %xmm0
    movsd %xmm10, %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_dens_ok
    movsd %xmm1, (%r15,%rax,8)
.L_qm_dens_ok:
    
    /* Check qm pressure */
    mov %r9, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%r15,%rax,8), %xmm0
    movsd %xmm11, %xmm1
    comisd %xmm1, %xmm0
    jge .L_qm_pres_ok
    movsd %xmm1, (%r15,%rax,8)
.L_qm_pres_ok:
    
    inc %r9
    jmp .L_i_loop
    
.L_i_loop_end:
    
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_weno, . - spark_weno
