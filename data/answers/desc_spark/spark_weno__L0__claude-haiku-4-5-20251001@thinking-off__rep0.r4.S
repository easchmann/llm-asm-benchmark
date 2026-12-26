.globl spark_weno
.text

/*
 * void spark_weno(long n, const double *q, const double *flat, double smalldens, 
 *                  double smallpres, double *qm, double *qp)
 *
 * Arguments (System V calling convention):
 * rdi = n
 * rsi = q
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8 = qp
 */

spark_weno:
    pushq %rbp
    movq %rsp, %rbp
    subq $96, %rsp
    
    /* Save parameters on stack */
    movsd %xmm0, -8(%rbp)       /* smalldens */
    movsd %xmm1, -16(%rbp)      /* smallpres */
    
    movq %rdi, -24(%rbp)        /* n */
    movq %rsi, -32(%rbp)        /* q */
    movq %rdx, -40(%rbp)        /* flat */
    movq %rcx, -48(%rbp)        /* qm */
    movq %r8, -56(%rbp)         /* qp */
    
    xorq %r9, %r9               /* i = 0 */
    
.L_loop_i:
    movq -24(%rbp), %rax
    cmpq %rax, %r9
    jge .L_end_loop_i
    
    /* Load f = flat[i] */
    movq -40(%rbp), %rax
    movsd (%rax,%r9,8), %xmm8   /* f in xmm8 */
    
    xorq %r10, %r10             /* v = 0 */
    
.L_loop_v:
    cmpq $7, %r10
    jge .L_end_loop_v
    
    /* Load s0, s1, s2, s3, s4 from q */
    /* Q(i, v) = q[7*(i+2)+v] */
    movq -32(%rbp), %rsi        /* q pointer */
    
    /* Calculate indices for each stencil point */
    movq %r9, %rax
    addq $2, %rax               /* i+2 */
    imulq $56, %rax             /* 7*8*(i+2) in bytes */
    addq %r10, %rax
    imulq $8, %rax              /* 8*v added */
    
    movsd (%rsi,%rax,1), %xmm2      /* s2 = Q(i, v) */
    movsd -56(%rsi,%rax,1), %xmm1   /* s1 = Q(i-1, v) */
    movsd -112(%rsi,%rax,1), %xmm0  /* s0 = Q(i-2, v) */
    movsd 56(%rsi,%rax,1), %xmm3    /* s3 = Q(i+1, v) */
    movsd 112(%rsi,%rax,1), %xmm4   /* s4 = Q(i+2, v) */
    
    /* Calculate b1: 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2 */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5          /* s0 - 2*s1 */
    addsd %xmm2, %xmm5          /* t = s0 - 2*s1 + s2 */
    
    movsd %xmm0, %xmm6
    movsd .LC0(%rip), %xmm7
    mulsd %xmm7, %xmm1
    subsd %xmm1, %xmm6          /* s0 - 4*s1 */
    movsd .LC1(%rip), %xmm7
    movsd %xmm2, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm6          /* u = s0 - 4*s1 + 3*s2 */
    
    movsd %xmm5, %xmm11
    mulsd %xmm11, %xmm11        /* t*t */
    movsd .LC2(%rip), %xmm12
    mulsd %xmm12, %xmm11        /* 13/12 * t^2 */
    
    movsd %xmm6, %xmm12
    mulsd %xmm12, %xmm12        /* u*u */
    movsd .LC3(%rip), %xmm13
    mulsd %xmm13, %xmm12        /* 1/4 * u^2 */
    
    addsd %xmm12, %xmm11        /* b1 */
    movsd %xmm11, -64(%rbp)     /* save b1 */
    
    /* Calculate b2: 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    subsd %xmm2, %xmm5          /* s1 - 2*s2 */
    addsd %xmm3, %xmm5          /* t = s1 - 2*s2 + s3 */
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6          /* u = s1 - s3 */
    
    movsd %xmm5, %xmm11
    mulsd %xmm11, %xmm11        /* t*t */
    movsd .LC2(%rip), %xmm12
    mulsd %xmm12, %xmm11        /* 13/12 * t^2 */
    
    movsd %xmm6, %xmm12
    mulsd %xmm12, %xmm12        /* u*u */
    movsd .LC3(%rip), %xmm13
    mulsd %xmm13, %xmm12        /* 1/4 * u^2 */
    
    addsd %xmm12, %xmm11        /* b2 */
    movsd %xmm11, -72(%rbp)     /* save b2 */
    
    /* Calculate b3: 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2 */
    movsd %xmm2, %xmm5
    subsd %xmm3, %xmm5
    subsd %xmm3, %xmm5          /* s2 - 2*s3 */
    addsd %xmm4, %xmm5          /* t = s2 - 2*s3 + s4 */
    
    movsd .LC1(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7          /* 3*s2 */
    movsd .LC0(%rip), %xmm6
    movsd %xmm3, %xmm9
    mulsd %xmm6, %xmm9          /* 4*s3 */
    subsd %xmm9, %xmm7
    addsd %xmm4, %xmm7          /* u = 3*s2 - 4*s3 + s4 */
    
    movsd %xmm5, %xmm11
    mulsd %xmm11, %xmm11        /* t*t */
    movsd .LC2(%rip), %xmm12
    mulsd %xmm12, %xmm11        /* 13/12 * t^2 */
    
    movsd %xmm7, %xmm12
    mulsd %xmm12, %xmm12        /* u*u */
    movsd .LC3(%rip), %xmm13
    mulsd %xmm13, %xmm12        /* 1/4 * u^2 */
    
    addsd %xmm12, %xmm11        /* b3 */
    movsd %xmm11, -80(%rbp)     /* save b3 */
    
    /* Calculate tau = |b1 - b3| */
    movsd -64(%rbp), %xmm5
    movsd -80(%rbp), %xmm6
    subsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jae .L_tau_positive
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm5
.L_tau_positive:
    movsd %xmm5, -88(%rbp)      /* save tau */
    
    /* Recalculate b1, b2, b3 with tau */
    movsd -64(%rbp), %xmm6
    movsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd -88(%rbp), %xmm7
    divsd %xmm6, %xmm7
    movsd .LC5(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -64(%rbp)      /* updated b1 = 1 + tau/(b1 + 1e-36) */
    
    movsd -72(%rbp), %xmm6
    movsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd -88(%rbp), %xmm7
    divsd %xmm6, %xmm7
    movsd .LC5(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -72(%rbp)      /* updated b2 = 1 + tau/(b2 + 1e-36) */
    
    movsd -80(%rbp), %xmm6
    movsd .LC4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd -88(%rbp), %xmm7
    divsd %xmm6, %xmm7
    movsd .LC5(%rip), %xmm9
    addsd %xmm9, %xmm7
    movsd %xmm7, -80(%rbp)      /* updated b3 = 1 + tau/(b3 + 1e-36) */
    
    /* Calculate up with weights 0.1, 0.6, 0.3 */
    movsd -64(%rbp), %xmm11
    movsd .LC6(%rip), %xmm12
    mulsd %xmm12, %xmm11        /* a1 = 0.1 * b1 */
    
    movsd -72(%rbp), %xmm12
    movsd .LC7(%rip), %xmm13
    mulsd %xmm13, %xmm12        /* a2 = 0.6 * b2 */
    
    movsd -80(%rbp), %xmm13
    movsd .LC8(%rip), %xmm14
    mulsd %xmm14, %xmm13        /* a3 = 0.3 * b3 */
    
    movsd %xmm11, %xmm15
    addsd %xmm12, %xmm15
    addsd %xmm13, %xmm15        /* a1 + a2 + a3 */
    
    movsd .LC5(%rip), %xmm14
    divsd %xmm15, %xmm14        /* inv = 1.0 / (a1 + a2 + a3) */
    
    /* First stencil: 2/6*s0 - 7/6*s1 + 11/6*s2 */
    movsd %xmm0, %xmm5
    movsd .LC9(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    movsd .LC10(%rip), %xmm7
    mulsd %xmm7, %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC11(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm14, %xmm5
    
    /* Second stencil: -1/6*s1 + 5/6*s2 + 2/6*s3 */
    movsd %xmm1, %xmm6
    movsd .LC12(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    movsd .LC9(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm12, %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    
    /* Third stencil: 2/6*s2 + 5/6*s3 - 1/6*s4 */
    movsd %xmm2, %xmm6
    movsd .LC9(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    movsd .LC12(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm13, %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5        /* up before flattening */
    
    /* Apply flattening: f * up + (1-f) * s2 */
    movsd %xmm8, %xmm6
    mulsd %xmm5, %xmm6
    movsd .LC5(%rip), %xmm7
    subsd %xmm8, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6        /* up */
    movsd %xmm6, -32(%rbp)    /* temp store up */
    
    /* Calculate um with weights 0.3, 0.6, 0.1 */
    movsd -64(%rbp), %xmm11
    movsd .LC8(%rip), %xmm12
    mulsd %xmm12, %xmm11        /* a1 = 0.3 * b1 */
    
    movsd -72(%rbp), %xmm12
    movsd .LC7(%rip), %xmm13
    mulsd %xmm13, %xmm12        /* a2 = 0.6 * b2 */
    
    movsd -80(%rbp), %xmm13
    movsd .LC6(%rip), %xmm14
    mulsd %xmm14, %xmm13        /* a3 = 0.1 * b3 */
    
    movsd %xmm11, %xmm15
    addsd %xmm12, %xmm15
    addsd %xmm13, %xmm15        /* a1 + a2 + a3 */
    
    movsd .LC5(%rip), %xmm14
    divsd %xmm15, %xmm14        /* inv = 1.0 / (a1 + a2 + a3) */
    
    /* First stencil: -1/6*s0 + 5/6*s1 + 2/6*s2 */
    movsd %xmm0, %xmm5
    movsd .LC12(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    movsd .LC13(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    movsd .LC9(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm11, %xmm5
    mulsd %xmm14, %xmm5
    
    /* Second stencil: 2/6*s1 + 5/6*s2 - 1/6*s3 */
    movsd %xmm1, %xmm6
    movsd .LC9(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    movsd .LC13(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    movsd .LC12(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm12, %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5
    
    /* Third stencil: 11/6*s2 - 7/6*s3 + 2/6*s4 */
    movsd %xmm2, %xmm6
    movsd .LC11(%rip), %xmm7
    mulsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    movsd .LC10(%rip), %xmm9
    mulsd %xmm9, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm4, %xmm7
    movsd .LC9(%rip), %xmm9
    mulsd %xmm9, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm13, %xmm6
    mulsd %xmm14, %xmm6
    addsd %xmm6, %xmm5        /* um before flattening */
    
    /* Apply flattening: f * um + (1-f) * s2 */
    movsd %xmm8, %xmm6
    mulsd %xmm5, %xmm6
    movsd .LC5(%rip), %xmm7
    subsd %xmm8, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6        /* um */
    
    /* Check monotonicity: (up - s2) * (s2 - um) <= 0 */
    movsd -32(%rbp), %xmm7    /* up */
    movsd %xmm7, %xmm9
    subsd %xmm2, %xmm9        /* up - s2 */
    movsd %xmm2, %xmm10
    subsd %xmm6, %xmm10       /* s2 - um */
    mulsd %xmm10, %xmm9
    
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm9
    ja .L_monotonic_ok
    
    /* Not monotonic: set up = um = s2 */
    movsd %xmm2, %xmm7
    movsd %xmm2, %xmm6
    
.L_monotonic_ok:
    /* Store qp[7*i+v] and qm[7*i+v] */
    movq %r9, %rax
    imulq $56, %rax             /* 7*8*i */
    addq %r10, %rax
    imulq $8, %rax              /* 8*v added */
    
    movq -56(%rbp), %rsi        /* qp pointer */
    movsd %xmm7, (%rsi,%rax,1)  /* qp[7*i+v] = up */
    
    movq -48(%rbp), %rsi        /* qm pointer */
    movsd %xmm6, (%rsi,%rax,1)  /* qm[7*i+v] = um */
    
    incq %r10
    jmp .L_loop_v
    
.L_end_loop_v:
    /* Clamp densities and pressures for cell i */
    movq %r9, %rax
    imulq $56, %rax             /* 7*8*i for DENS at v=0 */
    
    movq -56(%rbp), %rsi        /* qp pointer */
    movsd (%rsi,%rax,1), %xmm0  /* qp[7*i+DENS] */
    movsd -8(%rbp), %xmm1       /* smalldens */
    comisd %xmm1, %xmm0
    jae .L_qp_dens_ok
    movsd %xmm1, (%rsi,%rax,1)
.L_qp_dens_ok:
    
    movsd 32(%rsi,%rax,1), %xmm0  /* qp[7*i+PRES] at v=4 (4*8=32) */
    movsd -16(%rbp), %xmm1        /* smallpres */
    comisd %xmm1, %xmm0
    jae .L_qp_pres_ok
    movsd %xmm1, 32(%rsi,%rax,1)
.L_qp_pres_ok:
    
    movq -48(%rbp), %rsi        /* qm pointer */
    movsd (%rsi,%rax,1), %xmm0  /* qm[7*i+DENS] */
    movsd -8(%rbp), %xmm1       /* smalldens */
    comisd %xmm1, %xmm0
    jae .L_qm_dens_ok
    movsd %xmm1, (%rsi,%rax,1)
.L_qm_dens_ok:
    
    movsd 32(%rsi,%rax,1), %xmm0  /* qm[7*i+PRES] at v=4 (4*8=32) */
    movsd -16(%rbp), %xmm1        /* smallpres */
    comisd %xmm1, %xmm0
    jae .L_qm_pres_ok
    movsd %xmm1, 32(%rsi,%rax,1)
.L_qm_pres_ok:
    
    incq %r9
    jmp .L_loop_i
    
.L_end_loop_i:
    addq $96, %rsp
    popq %rbp
    retq

.section .rodata
.LC0: .double 4.0
.LC1: .double 3.0
.LC2: .double 1.0833333333333333
.LC3: .double 0.25
.LC4: .double 1e-36
.LC5: .double 1.0
.LC6: .double 0.1
.LC7: .double 0.6
.LC8: .double 0.3
.LC9: .double 0.33333333333333333
.LC10: .double 1.1666666666666667
.LC11: .double 1.8333333333333333
.LC12: .double 0.16666666666666666
.LC13: .double 0.83333333333333333
