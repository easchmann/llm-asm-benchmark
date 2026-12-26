.section .rodata
.align 8
const_13_12:    .double 1.08333333333333
const_0_25:     .double 0.25
const_1:        .double 1.0
const_eps:      .double 1e-36
const_0_1:      .double 0.1
const_0_6:      .double 0.6
const_0_3:      .double 0.3
const_2_6:      .double 0.333333333333333
const_neg7_6:   .double -1.166666666666667
const_11_6:     .double 1.833333333333333
const_neg1_6:   .double -0.166666666666667
const_5_6:      .double 0.833333333333333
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
    
    /* Arguments:
     * rdi = n
     * rsi = q
     * rdx = flat
     * xmm0 = smalldens
     * xmm1 = smallpres
     * rcx = qm
     * r8 = qp
     */
    
    sub $32, %rsp
    movsd %xmm0, -8(%rbp)       /* save smalldens */
    movsd %xmm1, -16(%rbp)      /* save smallpres */
    
    xor %r9, %r9                /* i = 0 */
    
.L_i_loop:
    cmp %rdi, %r9
    jge .L_i_loop_end
    
    movsd (%rdx,%r9,8), %xmm0   /* f = flat[i] */
    
    xor %r10, %r10              /* v = 0 */
    
.L_v_loop:
    cmp $7, %r10
    jge .L_v_loop_end
    
    /* Load stencil: s0=Q(i-2,v), s1=Q(i-1,v), s2=Q(i,v), s3=Q(i+1,v), s4=Q(i+2,v) */
    mov %r9, %r11
    add $2, %r11                /* i+2 for offset calculation */
    imul $7, %r11
    add %r10, %r11              /* offset for Q(i-2,v) = q[7*(i+2)+v] */
    
    movsd (%rsi,%r11,8), %xmm1  /* s0 = Q(i-2,v) */
    movsd 56(%rsi,%r11,8), %xmm2   /* s1 = Q(i-1,v) */
    movsd 112(%rsi,%r11,8), %xmm3  /* s2 = Q(i,v) */
    movsd 168(%rsi,%r11,8), %xmm4  /* s3 = Q(i+1,v) */
    movsd 224(%rsi,%r11,8), %xmm5  /* s4 = Q(i+2,v) */
    
    /* Calculate b1 */
    movsd %xmm1, %xmm6          /* s0 */
    subsd %xmm2, %xmm6          /* s0 - s1 */
    subsd %xmm2, %xmm6          /* s0 - 2*s1 */
    addsd %xmm3, %xmm6          /* s0 - 2*s1 + s2 = t1 */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7          /* t1*t1 */
    
    movsd %xmm1, %xmm6          /* s0 */
    subsd %xmm2, %xmm6          /* s0 - s1 */
    subsd %xmm2, %xmm6          /* s0 - 2*s1 */
    subsd %xmm2, %xmm6          /* s0 - 3*s1 */
    subsd %xmm2, %xmm6          /* s0 - 4*s1 */
    addsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    addsd %xmm3, %xmm6          /* s0 - 4*s1 + 3*s2 = u1 */
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8          /* u1*u1 */
    
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm6
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6          /* b1 */
    
    sub $64, %rsp
    movsd %xmm6, 0(%rsp)        /* b1 */
    
    /* Calculate b2 */
    movsd %xmm2, %xmm6          /* s1 */
    subsd %xmm3, %xmm6          /* s1 - s2 */
    subsd %xmm3, %xmm6          /* s1 - 2*s2 */
    addsd %xmm4, %xmm6          /* s1 - 2*s2 + s3 = t2 */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7          /* t2*t2 */
    
    movsd %xmm2, %xmm6          /* s1 */
    subsd %xmm4, %xmm6          /* s1 - s3 = u2 */
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8          /* u2*u2 */
    
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm6
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6          /* b2 */
    
    movsd %xmm6, 8(%rsp)        /* b2 */
    
    /* Calculate b3 */
    movsd %xmm3, %xmm6          /* s2 */
    subsd %xmm4, %xmm6          /* s2 - s3 */
    subsd %xmm4, %xmm6          /* s2 - 2*s3 */
    addsd %xmm5, %xmm6          /* s2 - 2*s3 + s4 = t3 */
    movsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7          /* t3*t3 */
    
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm3, %xmm6          /* 3*s2 */
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6
    subsd %xmm4, %xmm6          /* 3*s2 - 4*s3 */
    addsd %xmm5, %xmm6          /* 3*s2 - 4*s3 + s4 = u3 */
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8          /* u3*u3 */
    
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm6
    movsd const_0_25(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6          /* b3 */
    
    movsd %xmm6, 16(%rsp)       /* b3 */
    
    /* tau = |b1 - b3| */
    movsd 0(%rsp), %xmm6        /* b1 */
    movsd 16(%rsp), %xmm7       /* b3 */
    subsd %xmm7, %xmm6          /* b1 - b3 */
    movsd const_0(%rip), %xmm7
    comisd %xmm7, %xmm6
    jge .L_tau_pos3
    movsd const_0(%rip), %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm7, %xmm6
.L_tau_pos3:
    movsd %xmm6, 24(%rsp)       /* tau */
    
    /* Update b values: b_i = 1 + tau / (b_i + eps) */
    movsd const_eps(%rip), %xmm7
    movsd 0(%rsp), %xmm6        /* b1 */
    addsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm8       /* tau */
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, 0(%rsp)        /* b1 updated */
    
    movsd const_eps(%rip), %xmm7
    movsd 8(%rsp), %xmm6        /* b2 */
    addsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm8
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, 8(%rsp)        /* b2 updated */
    
    movsd const_eps(%rip), %xmm7
    movsd 16(%rsp), %xmm6       /* b3 */
    addsd %xmm7, %xmm6
    movsd 24(%rsp), %xmm8
    divsd %xmm6, %xmm8
    movsd const_1(%rip), %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, 16(%rsp)       /* b3 updated */
    
    /* Save stencil values */
    movsd %xmm1, 32(%rsp)       /* s0 */
    movsd %xmm2, 40(%rsp)       /* s1 */
    movsd %xmm3, 48(%rsp)       /* s2 */
    
    /* Compute UP: a_i weights are 0.1, 0.6, 0.3 */
    movsd const_0_1(%rip), %xmm6
    movsd 0(%rsp), %xmm7
    mulsd %xmm6, %xmm7          /* a1 */
    
    movsd const_0_6(%rip), %xmm6
    movsd 8(%rsp), %xmm8
    mulsd %xmm6, %xmm8          /* a2 */
    
    movsd const_0_3(%rip), %xmm6
    movsd 16(%rsp), %xmm9
    mulsd %xmm6, %xmm9          /* a3 */
    
    movsd %xmm7, %xmm6
    addsd %xmm8, %xmm6
    addsd %xmm9, %xmm6          /* sum a_i */
    movsd const_1(%rip), %xmm10
    divsd %xmm6, %xmm10         /* inv */
    
    /* up = inv * [a1 * p1 + a2 * p2 + a3 * p3] */
    movsd const_2_6(%rip), %xmm6
    movsd 32(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* 2/6*s0 */
    movsd const_neg7_6(%rip), %xmm6
    movsd 40(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* -7/6*s1 */
    addsd %xmm12, %xmm11
    movsd const_11_6(%rip), %xmm6
    movsd 48(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* 11/6*s2 */
    addsd %xmm12, %xmm11        /* p1 */
    mulsd %xmm7, %xmm11         /* a1 * p1 */
    movsd %xmm11, 56(%rsp)
    
    movsd const_neg1_6(%rip), %xmm6
    movsd 40(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* -1/6*s1 */
    movsd const_5_6(%rip), %xmm6
    movsd 48(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* 5/6*s2 */
    addsd %xmm12, %xmm11
    movsd const_2_6(%rip), %xmm6
    movsd %xmm4, %xmm12
    mulsd %xmm6, %xmm12         /* 2/6*s3 */
    addsd %xmm12, %xmm11        /* p2 */
    mulsd %xmm8, %xmm11         /* a2 * p2 */
    movsd 56(%rsp), %xmm6
    addsd %xmm11, %xmm6
    movsd %xmm6, 56(%rsp)
    
    movsd const_2_6(%rip), %xmm6
    movsd 48(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* 2/6*s2 */
    movsd const_5_6(%rip), %xmm6
    movsd %xmm4, %xmm12
    mulsd %xmm6, %xmm12         /* 5/6*s3 */
    addsd %xmm12, %xmm11
    movsd const_neg1_6(%rip), %xmm6
    movsd %xmm5, %xmm12
    mulsd %xmm6, %xmm12         /* -1/6*s4 */
    addsd %xmm12, %xmm11        /* p3 */
    mulsd %xmm9, %xmm11         /* a3 * p3 */
    movsd 56(%rsp), %xmm6
    addsd %xmm11, %xmm6
    movsd %xmm6, 56(%rsp)       /* sum */
    
    movsd 56(%rsp), %xmm6
    mulsd %xmm10, %xmm6         /* inv * sum */
    movsd %xmm0, %xmm11         /* f */
    movsd 48(%rsp), %xmm12      /* s2 */
    mulsd %xmm11, %xmm6         /* f * up */
    movsd const_1(%rip), %xmm7
    subsd %xmm11, %xmm7         /* 1 - f */
    mulsd %xmm7, %xmm12         /* (1-f) * s2 */
    addsd %xmm12, %xmm6         /* up = f*up + (1-f)*s2 */
    movsd %xmm6, 56(%rsp)       /* save up */
    
    /* Compute UM: a_i weights are 0.3, 0.6, 0.1 */
    movsd const_0_3(%rip), %xmm6
    movsd 0(%rsp), %xmm7
    mulsd %xmm6, %xmm7          /* a1 */
    
    movsd const_0_6(%rip), %xmm6
    movsd 8(%rsp), %xmm8
    mulsd %xmm6, %xmm8          /* a2 */
    
    movsd const_0_1(%rip), %xmm6
    movsd 16(%rsp), %xmm9
    mulsd %xmm6, %xmm9          /* a3 */
    
    movsd %xmm7, %xmm6
    addsd %xmm8, %xmm6
    addsd %xmm9, %xmm6
    movsd const_1(%rip), %xmm10
    divsd %xmm6, %xmm10         /* inv */
    
    /* um = inv * [a1 * p1 + a2 * p2 + a3 * p3] */
    movsd const_neg1_6(%rip), %xmm6
    movsd 32(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* -1/6*s0 */
    movsd const_5_6(%rip), %xmm6
    movsd 40(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* 5/6*s1 */
    addsd %xmm12, %xmm11
    movsd const_2_6(%rip), %xmm6
    movsd 48(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* 2/6*s2 */
    addsd %xmm12, %xmm11        /* p1 */
    mulsd %xmm7, %xmm11         /* a1 * p1 */
    movsd %xmm11, 32(%rsp)
    
    movsd const_2_6(%rip), %xmm6
    movsd 40(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* 2/6*s1 */
    movsd const_5_6(%rip), %xmm6
    movsd 48(%rsp), %xmm12
    mulsd %xmm6, %xmm12         /* 5/6*s2 */
    addsd %xmm12, %xmm11
    movsd const_neg1_6(%rip), %xmm6
    movsd %xmm4, %xmm12
    mulsd %xmm6, %xmm12         /* -1/6*s3 */
    addsd %xmm12, %xmm11        /* p2 */
    mulsd %xmm8, %xmm11         /* a2 * p2 */
    movsd 32(%rsp), %xmm6
    addsd %xmm11, %xmm6
    movsd %xmm6, 32(%rsp)
    
    movsd const_11_6(%rip), %xmm6
    movsd 48(%rsp), %xmm11
    mulsd %xmm6, %xmm11         /* 11/6*s2 */
    movsd const_neg7_6(%rip), %xmm6
    movsd %xmm4, %xmm12
    mulsd %xmm6, %xmm12         /* -7/6*s3 */
    addsd %xmm12, %xmm11
    movsd const_2_6(%rip), %xmm6
    movsd %xmm5, %xmm12
    mulsd %xmm6, %xmm12         /* 2/6*s4 */
    addsd %xmm12, %xmm11        /* p3 */
    mulsd %xmm9, %xmm11         /* a3 * p3 */
    movsd 32(%rsp), %xmm6
    addsd %xmm11, %xmm6
    movsd %xmm6, 32(%rsp)       /* sum */
    
    movsd 32(%rsp), %xmm6
    mulsd %xmm10, %xmm6         /* inv * sum */
    movsd %xmm0, %xmm11         /* f */
    movsd 48(%rsp), %xmm12      /* s2 */
    mulsd %xmm11, %xmm6         /* f * um */
    movsd const_1(%rip), %xmm7
    subsd %xmm11, %xmm7         /* 1 - f */
    mulsd %xmm7, %xmm12         /* (1-f) * s2 */
    addsd %xmm12, %xmm6         /* um = f*um + (1-f)*s2 */
    movsd %xmm6, 32(%rsp)       /* save um */
    
    /* Monotonicity check */
    movsd 56(%rsp), %xmm6       /* up */
    subsd 48(%rsp), %xmm6       /* up - s2 */
    movsd 48(%rsp), %xmm7       /* s2 */
    subsd 32(%rsp), %xmm7       /* s2 - um */
    mulsd %xmm7, %xmm6
    movsd const_0(%rip), %xmm7
    comisd %xmm7, %xmm6
    jg .L_mono_ok3
    movsd 48(%rsp), %xmm6
    movsd %xmm6, 56(%rsp)
    movsd %xmm6, 32(%rsp)
.L_mono_ok3:
    
    /* Store results */
    mov %r9, %rax
    add $2, %rax                /* i+2 for offset calculation */
    imul $7, %rax
    add %r10, %rax              /* offset for qp[7*i+v] */
    
    movsd 56(%rsp), %xmm6
    movsd %xmm6, (%r8,%rax,8)   /* qp[7*i+v] = up */
    
    movsd 32(%rsp), %xmm6
    movsd %xmm6, (%rcx,%rax,8)  /* qm[7*i+v] = um */
    
    add $64, %rsp
    
    inc %r10
    jmp .L_v_loop
    
.L_v_loop_end:
    
    /* Floor densities and pressures */
    mov %r9, %rax
    add $2, %rax                /* i+2 for offset calculation */
    imul $7, %rax
    
    /* qp[7*i+DENS] */
    movsd (%r8,%rax,8), %xmm6
    movsd -8(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jge .L_qp_dens_ok
    movsd %xmm7, (%r8,%rax,8)
.L_qp_dens_ok:
    
    /* qp[7*i+PRES] = qp[7*i+4] */
    mov %r9, %r11
    add $2, %r11
    imul $7, %r11
    add $4, %r11
    movsd (%r8,%r11,8), %xmm6
    movsd -16(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jge .L_qp_pres_ok
    movsd %xmm7, (%r8,%r11,8)
.L_qp_pres_ok:
    
    /* qm[7*i+DENS] */
    mov %r9, %rax
    add $2, %rax
    imul $7, %rax
    movsd (%rcx,%rax,8), %xmm6
    movsd -8(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jge .L_qm_dens_ok
    movsd %xmm7, (%rcx,%rax,8)
.L_qm_dens_ok:
    
    /* qm[7*i+PRES] */
    mov %r9, %r11
    add $2, %r11
    imul $7, %r11
    add $4, %r11
    movsd (%rcx,%r11,8), %xmm6
    movsd -16(%rbp), %xmm7
    comisd %xmm7, %xmm6
    jge .L_qm_pres_ok
    movsd %xmm7, (%rcx,%r11,8)
.L_qm_pres_ok:
    
    inc %r9
    jmp .L_i_loop
    
.L_i_loop_end:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_weno, . - spark_weno
