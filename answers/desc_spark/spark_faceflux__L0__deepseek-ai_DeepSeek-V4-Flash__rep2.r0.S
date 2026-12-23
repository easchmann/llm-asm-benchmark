/* spark_faceflux.S */
.text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $536, %rsp
    
    /* Save arguments */
    movq %rdi, -8(%rbp)    /* n */
    movq %rsi, -16(%rbp)   /* q */
    movq %rdx, -24(%rbp)   /* shock */
    movq %rcx, -32(%rbp)   /* hybrid */
    movsd %xmm0, -40(%rbp) /* tiny */
    movsd %xmm1, -48(%rbp) /* smalldens */
    movsd %xmm2, -56(%rbp) /* smallpres */
    movsd %xmm3, -64(%rbp) /* cvisc */
    movq %r8, -72(%rbp)    /* flux */
    
    /* allocate stack space for prevp[7], qm[7], qp[7] (doubles) */
    leaq -136(%rbp), %r12   /* prevp */
    leaq -192(%rbp), %r13   /* qm */
    leaq -248(%rbp), %r14   /* qp */
    
    /* loop c from -1 to n */
    movq $-1, %r15          /* c */
.loop_c:
    /* reconstruct(q, c, flattening(q, c), smalldens, smallpres, qm, qp) */
    /* flattening(q, c) in xmm0 */
    movq -16(%rbp), %rdi    /* q */
    movq %r15, %rsi         /* c */
    call flattening_func
    movsd %xmm0, %xmm4     /* f */
    
    /* call reconstruct */
    movq -16(%rbp), %rdi
    movq %r15, %rsi
    movsd %xmm4, %xmm0      /* f */
    movsd -48(%rbp), %xmm1  /* smalldens */
    movsd -56(%rbp), %xmm2  /* smallpres */
    movq %r13, %rcx         /* qm */
    movq %r14, %rdx         /* qp */
    call reconstruct_func
    
    /* if (c >= 0) */
    cmpq $0, %r15
    jl .skip_flux
    
    /* compute face index = c */
    movq %r15, %rax
    imulq $5, %rax
    leaq (%rax,%rax,4), %rax   /* 5*c */
    addq -72(%rbp), %rax       /* flux + 5*c */
    movq %rax, -80(%rbp)      /* F */
    
    /* get pointers a = &Q(c-1,0), b = &Q(c,0) */
    leaq -1(%r15), %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    movq -16(%rbp), %rcx
    addq %rcx, %rax
    movq %rax, -88(%rbp)      /* a */
    movq %r15, %rax
    imulq $7, %rax
    addq $28, %rax
    shlq $3, %rax
    movq -16(%rbp), %rcx
    addq %rcx, %rax
    movq %rax, -96(%rbp)      /* b */
    
    /* riemann(prevp, qm, hybrid && (shock[c]||shock[c+1]), tiny, F) */
    movq %r12, %rdi           /* prevp */
    movq %r13, %rsi           /* qm */
    movq -32(%rbp), %rax      /* hybrid */
    testq %rax, %rax
    je .hll_false
    /* compute shock[c] || shock[c+1] */
    movq -24(%rbp), %rcx
    movq %r15, %rdx
    imulq $8, %rdx
    movq (%rcx,%rdx), %rax    /* shock[c] */
    testq %rax, %rax
    jne .shock_true
    movq %r15, %rdx
    incq %rdx
    imulq $8, %rdx
    movq (%rcx,%rdx), %rax    /* shock[c+1] */
    testq %rax, %rax
    jne .shock_true
.shock_false:
    xorl %edx, %edx
    jmp .hll_done
.shock_true:
    movl $1, %edx
.hll_done:
    jmp .hll_computed
.hll_false:
    xorl %edx, %edx
.hll_computed:
    movq %rdx, %rcx           /* hll flag */
    movsd -40(%rbp), %xmm0    /* tiny */
    movq -80(%rbp), %r8       /* F */
    call riemann_func
    
    /* compute a, b velocities */
    movq -88(%rbp), %rax      /* a */
    movq -96(%rbp), %rbx      /* b */
    movsd 8(%rax), %xmm0      /* a[VELX] */
    movsd 8(%rbx), %xmm1      /* b[VELX] */
    subsd %xmm1, %xmm0
    movsd -64(%rbp), %xmm1    /* cvisc */
    mulsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm0, %xmm1        /* d>0 ? d : 0 */
    movsd %xmm1, -104(%rbp)   /* avisc */
    
    /* compute ea and eb */
    /* ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE] */
    movsd (%rax), %xmm0       /* a[DENS] */
    movsd 8(%rax), %xmm1      /* a[VELX] */
    mulsd %xmm1, %xmm1
    movsd 16(%rax), %xmm2     /* a[VELY] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rax), %xmm2     /* a[VELZ] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd .half_const(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm0     /* a[RHOE] */
    addsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)   /* ea */
    
    /* eb */
    movsd (%rbx), %xmm0       /* b[DENS] */
    movsd 8(%rbx), %xmm1      /* b[VELX] */
    mulsd %xmm1, %xmm1
    movsd 16(%rbx), %xmm2     /* b[VELY] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rbx), %xmm2     /* b[VELZ] */
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rbx), %xmm0     /* b[RHOE] */
    addsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)   /* eb */
    
    /* Update F with artificial viscosity */
    movq -80(%rbp), %rax      /* F */
    movsd -104(%rbp), %xmm0   /* avisc */
    
    /* F[0] += avisc * (a[DENS] - b[DENS]) */
    movsd (%rax), %xmm1
    movsd -88(%rbp), %rcx
    movsd (%rcx), %xmm2
    movsd -96(%rbp), %rdx
    subsd (%rdx), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax)
    
    /* F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX]) */
    movsd 8(%rax), %xmm1
    movsd (%rcx), %xmm2
    movsd 8(%rcx), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 8(%rdx), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 8(%rax)
    
    /* F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY]) */
    movsd 16(%rax), %xmm1
    movsd (%rcx), %xmm2
    movsd 16(%rcx), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 16(%rdx), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 16(%rax)
    
    /* F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ]) */
    movsd 24(%rax), %xmm1
    movsd (%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    mulsd %xmm3, %xmm2
    movsd (%rdx), %xmm3
    movsd 24(%rdx), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 24(%rax)
    
    /* F[4] += avisc * (ea - eb) */
    movsd 32(%rax), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rax)
    
.skip_flux:
    /* copy qp to prevp */
    movq %r14, %rsi
    movq %r12, %rdi
    movl $7, %ecx
    rep movsq
    
    /* increment c */
    incq %r15
    movq -8(%rbp), %rax
    cmpq %rax, %r15
    jle .loop_c
    
.done:
    addq $536, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Helper function: flattening */
flattening_func:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    subq $64, %rsp
    
    movsd .one_const(%rip), %xmm0   /* m = 1.0 */
    movq %rdi, -8(%rbp)   /* q */
    movq %rsi, -16(%rbp)  /* i */
    
    /* ii from i-1 to i+1 */
    movq -16(%rbp), %rax
    decq %rax
    movq %rax, -24(%rbp)  /* ii */
.flat_loop:
    /* compute dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1   /* PRES of ii+1 */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2   /* PRES of ii-1 */
    subsd %xmm2, %xmm1
    movsd %xmm1, -32(%rbp)  /* dp */
    
    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm1
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 32(%rax), %xmm2
    subsd %xmm2, %xmm1
    movsd %xmm1, -40(%rbp)  /* dp2 */
    
    /* ad = fabs(dp), ad2 = fabs(dp2) */
    movsd -32(%rbp), %xmm1
    andpd .abs_mask(%rip), %xmm1
    movsd %xmm1, -48(%rbp)   /* ad */
    movsd -40(%rbp), %xmm1
    andpd .abs_mask(%rip), %xmm1
    movsd %xmm1, -56(%rbp)   /* ad2 */
    
    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    movsd -56(%rbp), %xmm1
    comisd .eps_const(%rip), %xmm1
    ja .ad2_ok
    movsd .eps_const(%rip), %xmm1
.ad2_ok:
    movsd -48(%rbp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)   /* beta */
    
    /* z = ad / (Q(ii,GAMC)*Q(ii,PRES)) */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 40(%rax), %xmm1    /* GAMC */
    movsd 32(%rax), %xmm2    /* PRES */
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, -72(%rbp)   /* z */
    
    /* f = (0.85 - beta) / (0.85 - 0.75) */
    movsd .p85(%rip), %xmm1
    subsd -64(%rbp), %xmm1
    movsd .p10(%rip), %xmm2
    divsd %xmm2, %xmm1
    /* clamp f to [0,1] */
    movsd %xmm1, %xmm0
    comisd .one_const(%rip), %xmm0
    jbe .f_less1
    movsd .one_const(%rip), %xmm0
.f_less1:
    comisd .zero_const(%rip), %xmm0
    jae .f_pos
    xorpd %xmm0, %xmm0
.f_pos:
    movsd %xmm0, -80(%rbp)   /* f */
    
    /* check if Q(ii+1,VELX) < Q(ii-1,VELX) */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 8(%rax), %xmm1     /* VELX of ii+1 */
    movq -8(%rbp), %rax
    movq -24(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd 8(%rax), %xmm2     /* VELX of ii-1 */
    comisd %xmm2, %xmm1
    jae .velocity_not_less
    
    /* fz = (0.75 - z) / (0.75 - 0.25) */
    movsd .p75(%rip), %xmm1
    subsd -72(%rbp), %xmm1
    movsd .p50(%rip), %xmm2
    divsd %xmm2, %xmm1
    /* clamp fz to [0,1] */
    movsd %xmm1, %xmm1
    comisd .one_const(%rip), %xmm1
    jbe .fz_less1
    movsd .one_const(%rip), %xmm1
.fz_less1:
    comisd .zero_const(%rip), %xmm1
    jae .fz_pos
    xorpd %xmm1, %xmm1
.fz_pos:
    /* f = max(f,fz) */
    comisd -80(%rbp), %xmm1
    jbe .no_update_f
    movsd %xmm1, -80(%rbp)
.no_update_f:
    jmp .flat_finish
.velocity_not_less:
    movsd .one_const(%rip), %xmm1
    movsd %xmm1, -80(%rbp)   /* f = 1.0 */
.flat_finish:
    /* m = min(m, f) */
    movsd %xmm0, %xmm2
    mulsd -80(%rbp), %xmm2
    /* min */
    movsd -80(%rbp), %xmm1
    comisd %xmm2, %xmm1
    jbe .m_smaller
    movsd %xmm2, %xmm0
.m_smaller:
    
    /* next ii */
    incq -24(%rbp)
    movq -16(%rbp), %rax
    incq %rax
    cmpq %rax, -24(%rbp)
    jle .flat_loop
    
    addq $64, %rsp
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Helper: reconstruct */
reconstruct_func:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $72, %rsp
    
    movq %rdi, -8(%rbp)     /* q */
    movq %rsi, -16(%rbp)    /* i */
    movsd %xmm0, -24(%rbp)  /* f */
    movsd %xmm1, -32(%rbp)  /* smalldens */
    movsd %xmm2, -40(%rbp)  /* smallpres */
    movq %rcx, -48(%rbp)    /* qm */
    movq %rdx, -56(%rbp)    /* qp */
    
    /* for v=0..6 */
    xorl %r12d, %r12d       /* v */
.rec_loop:
    /* load s0..s4 */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    subq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movq %r12, %rdx
    shlq $3, %rdx
    movsd (%rax,%rdx), %xmm0   /* s0 */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    decq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm1   /* s1 */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm2   /* s2 */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    incq %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm3   /* s3 */
    movq -8(%rbp), %rax
    movq -16(%rbp), %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $28, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    movsd (%rax,%rdx), %xmm4   /* s4 */
    
    /* compute b1,b2,b3,tau etc. */
    /* t = s0 - 2*s1 + s2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    /* u = s0 - 4*s1 + 3*s2 */
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    addsd %xmm7, %xmm6
    /* b1 = 13/12*t*t + 0.25*u*u */
    mulsd %xmm5, %xmm5
    movsd .b13_12(%rip), %xmm7
    mulsd %xmm7, %xmm5
    mulsd %xmm6, %xmm6
    movsd .p25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -64(%rbp)   /* b1 */
    
    /* t = s1 - 2*s2 + s3 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    /* u = s1 - s3 */
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    /* b2 = 13/12*t*t + 0.25*u*u */
    mulsd %xmm5, %xmm5
    movsd .b13_12(%rip), %xmm7
    mulsd %xmm7, %xmm5
    mulsd %xmm6, %xmm6
    movsd .p25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -72(%rbp)   /* b2 */
    
    /* t = s2 - 2*s3 + s4 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    /* u = 3*s2 - 4*s3 + s4 */
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    /* b3 = 13/12*t*t + 0.25*u*u */
    mulsd %xmm5, %xmm5
    movsd .b13_12(%rip), %xmm7
    mulsd %xmm7, %xmm5
    mulsd %xmm6, %xmm6
    movsd .p25(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -80(%rbp)   /* b3 */
    
    /* tau = |b1 - b3| */
    movsd -64(%rbp), %xmm5
    subsd -80(%rbp), %xmm5
    andpd .abs_mask(%rip), %xmm5
    movsd %xmm5, -88(%rbp)   /* tau */
    
    /* b1 = 1.0 + tau/(b1+1e-36) */
    movsd -64(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one_const(%rip), %xmm6
    movsd %xmm6, -64(%rbp)
    /* b2 similarly */
    movsd -72(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one_const(%rip), %xmm6
    movsd %xmm6, -72(%rbp)
    /* b3 */
    movsd -80(%rbp), %xmm5
    addsd .eps36(%rip), %xmm5
    movsd -88(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd .one_const(%rip), %xmm6
    movsd %xmm6, -80(%rbp)
    
    /* a1=0.1*b1, a2=0.6*b2, a3=0.3*b3 */
    movsd -64(%rbp), %xmm5
    mulsd .p1(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .p3(%rip), %xmm7
    /* inv = 1/(a1+a2+a3) */
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd .one_const(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)   /* inv for up */
    
    /* up = inv*(a1*(2/6*s0 -7/6*s1+11/6*s2) + a2*(-1/6*s1+5/6*s2+2/6*s3) + a3*(2/6*s2+5/6*s3-1/6*s4) ) */
    /* compute first polynomial */
    movsd .t2_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .nm7_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -64(%rbp), %xmm5
    /* second polynomial */
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm7
    mulsd -72(%rbp), %xmm7
    addsd %xmm7, %xmm5
    /* third polynomial */
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm6, %xmm7
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm7
    mulsd -80(%rbp), %xmm7
    addsd %xmm7, %xmm5
    mulsd -96(%rbp), %xmm5
    /* up = f*up + (1-f)*s2 */
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one_const(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -104(%rbp)  /* up */
    
    /* repeat for um with different a's */
    /* a1=0.3*b1, a2=0.6*b2, a3=0.1*b3 */
    movsd -64(%rbp), %xmm5
    mulsd .p3(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd .p6(%rip), %xmm6
    movsd -80(%rbp), %xmm7
    mulsd .p1(%rip), %xmm7
    addsd %xmm6, %xmm5
    addsd %xmm7, %xmm5
    movsd .one_const(%rip), %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)  /* inv for um */
    
    /* um = inv*(a1*(-1/6*s0+5/6*s1+2/6*s2) + a2*(2/6*s1+5/6*s2-1/6*s3) + a3*(11/6*s2-7/6*s3+2/6*s4) ) */
    /* first poly */
    movsd .nm1_6(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .t5_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd -64(%rbp), %xmm5
    /* second */
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm1, %xmm6
    movsd .t5_6(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm6, %xmm7
    movsd .nm1_6(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm7
    mulsd -72(%rbp), %xmm7
    addsd %xmm7, %xmm5
    /* third */
    movsd .t11_6(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .nm7_6(%rip), %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm6, %xmm7
    movsd .t2_6(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm7
    mulsd -80(%rbp), %xmm7
    addsd %xmm7, %xmm5
    mulsd -112(%rbp), %xmm5
    /* um = f*um + (1-f)*s2 */
    movsd -24(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    movsd .one_const(%rip), %xmm7
    subsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm5, -120(%rbp)  /* um */
    
    /* check (up-s2)*(s2-um) <= 0 */
    movsd -104(%rbp), %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd -120(%rbp), %xmm6
    mulsd %xmm6, %xmm5
    comisd .zero_const(%rip), %xmm5
    ja .no_fix
    /* set up=s2, um=s2 */
    movsd %xmm2, -104(%rbp)
    movsd %xmm2, -120(%rbp)
.no_fix:
    
    /* write qp[v]=up, qm[v]=um */
    movq -56(%rbp), %rax
    movq %r12, %rdx
    shlq $3, %rdx
    movsd -104(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)
    movq -48(%rbp), %rax
    movsd -120(%rbp), %xmm5
    movsd %xmm5, (%rax,%rdx)
    
    /* next v */
    incq %r12
    cmpq $7, %r12
    jl .rec_loop
    
    /* post-process densities and pressures */
    /* qp[DENS] */
    movq -56(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -32(%rbp), %xmm0
    jae .qp_dens_ok
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qp_dens_ok:
    /* qp[PRES] */
    movq -56(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -40(%rbp), %xmm0
    jae .qp_pres_ok
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qp_pres_ok:
    /* qm[DENS] */
    movq -48(%rbp), %rax
    movsd (%rax), %xmm0
    comisd -32(%rbp), %xmm0
    jae .qm_dens_ok
    movsd -32(%rbp), %xmm0
    movsd %xmm0, (%rax)
.qm_dens_ok:
    /* qm[PRES] */
    movq -48(%rbp), %rax
    movsd 32(%rax), %xmm0
    comisd -40(%rbp), %xmm0
    jae .qm_pres_ok
    movsd -40(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
.qm_pres_ok:
    
    addq $72, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

/* Helper: riemann */
riemann_func:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $264, %rsp
    
    movq %rdi, -8(%rbp)     /* L */
    movq %rsi, -16(%rbp)    /* R */
    movq %rcx, -24(%rbp)    /* hll */
    movsd %xmm0, -32(%rbp)  /* tiny */
    movq %r8, -40(%rbp)     /* F */
    
    /* load L and R */
    movq -8(%rbp), %rax
    movsd (%rax), %xmm0     /* rL */
    movsd 8(%rax), %xmm1    /* uL */
    movsd 32(%rax), %xmm2   /* pL */
    movq -16(%rbp), %rax
    movsd (%rax), %xmm3     /* rR */
    movsd 8(%rax), %xmm4    /* uR */
    movsd 32(%rax), %xmm5   /* pR */
    movsd %xmm0, -48(%rbp)  /* rL */
    movsd %xmm1, -56(%rbp)  /* uL */
    movsd %xmm2, -64(%rbp)  /* pL */
    movsd %xmm3, -72(%rbp)  /* rR */
    movsd %xmm4, -80(%rbp)  /* uR */
    movsd %xmm5, -88(%rbp)  /* pR */
    
    /* check tiny */
    movsd -48(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .r_ok1
    comisd .zero_const(%rip), %xmm0
    jbe .r_ok1
    jmp .set_zero
.r_ok1:
    movsd -72(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .r_ok2
    comisd .zero_const(%rip), %xmm0
    jbe .r_ok2
    jmp .set_zero
.r_ok2:
    movsd -64(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .r_ok3
    comisd .zero_const(%rip), %xmm0
    jbe .r_ok3
    jmp .set_zero
.r_ok3:
    movsd -88(%rbp), %xmm0
    comisd -32(%rbp), %xmm0
    jae .r_ok4
    comisd .zero_const(%rip), %xmm0
    jbe .r_ok4
    jmp .set_zero
.r_ok4:
    jmp .not_zero
.set_zero:
    movq -40(%rbp), %rax
    xorl %ecx, %ecx
.zero_loop:
    movsd .zero_const(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .zero_loop
    jmp .riemann_end
    
.not_zero:
    /* cL = sqrt(L[GAMC]*pL/rL) */
    movq -8(%rbp), %rax
    movsd 40(%rax), %xmm0   /* GAMC */
    mulsd -64(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -96(%rbp)  /* cL */
    /* cR */
    movq -16(%rbp), %rax
    movsd 40(%rax), %xmm0
    mulsd -88(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -104(%rbp) /* cR */
    
    /* SL = min(uL-cL, uR-cR) */
    movsd -56(%rbp), %xmm0
    subsd -96(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    subsd -104(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp) /* SL */
    /* SR = max(uL+cL, uR+cR) */
    movsd -56(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    addsd -104(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -120(%rbp) /* SR */
    
    /* compute u2L, u2R */
    movq -8(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp) /* u2L */
    movq -16(%rbp), %rax
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -136(%rbp) /* u2R */
    
    /* UL, UR, FL, FR */
    movsd -48(%rbp), %xmm0
    movsd %xmm0, -144(%rbp) /* UL[0] */
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -152(%rbp) /* UL[1] */
    movq -8(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -160(%rbp) /* UL[2] */
    movq -8(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -48(%rbp), %xmm0
    movsd %xmm0, -168(%rbp) /* UL[3] */
    movsd -128(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -48(%rbp), %xmm0
    movq -8(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -176(%rbp) /* UL[4] */
    
    movsd -72(%rbp), %xmm0
    movsd %xmm0, -184(%rbp) /* UR[0] */
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -192(%rbp) /* UR[1] */
    movq -16(%rbp), %rax
    movsd 16(%rax), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -200(%rbp) /* UR[2] */
    movq -16(%rbp), %rax
    movsd 24(%rax), %xmm0
    mulsd -72(%rbp), %xmm0
    movsd %xmm0, -208(%rbp) /* UR[3] */
    movsd -136(%rbp), %xmm0
    mulsd .p5(%rip), %xmm0
    mulsd -72(%rbp), %xmm0
    movq -16(%rbp), %rax
    addsd 48(%rax), %xmm0
    movsd %xmm0, -216(%rbp) /* UR[4] */
    
    /* FL */
    movsd -48(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -224(%rbp) /* FL[0] */
    movsd -224(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -232(%rbp) /* FL[1] */
    movsd -224(%rbp), %xmm0
    movq -8(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -240(%rbp) /* FL[2] */
    movsd -224(%rbp), %xmm0
    movq -8(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -248(%rbp) /* FL[3] */
    movsd -176(%rbp), %xmm0
    addsd -64(%rbp), %xmm0
    mulsd -56(%rbp), %xmm0
    movsd %xmm0, -256(%rbp) /* FL[4] */
    
    /* FR */
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -264(%rbp) /* FR[0] */
    movsd -264(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    addsd -88(%rbp), %xmm0
    movsd %xmm0, -272(%rbp) /* FR[1] */
    movsd -264(%rbp), %xmm0
    movq -16(%rbp), %rax
    mulsd 16(%rax), %xmm0
    movsd %xmm0, -280(%rbp) /* FR[2] */
    movsd -264(%rbp), %xmm0
    movq -16(%rbp), %rax
    mulsd 24(%rax), %xmm0
    movsd %xmm0, -288(%rbp) /* FR[3] */
    movsd -216(%rbp), %xmm0
    addsd -88(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd %xmm0, -296(%rbp) /* FR[4] */
    
    /* if hll */
    cmpq $0, -24(%rbp)
    je .not_hll
    
    /* hll case */
    movsd -112(%rbp), %xmm0
    comisd .zero_const(%rip), %xmm0
    jbe .hll_sl_notpos
    /* SL>0: F=FL */
    movq -40(%rbp), %rax
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
.hll_sl_notpos:
    movsd -120(%rbp), %xmm0
    comisd .zero_const(%rip), %xmm0
    jae .hll_sr_notneg
    /* SR<0: F=FR */
    movq -40(%rbp), %rax
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
.hll_sr_notneg:
    /* between: F = (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL) */
    movsd -120(%rbp), %xmm0
    subsd -112(%rbp), %xmm0
    movsd %xmm0, -304(%rbp) /* denom */
    movq -40(%rbp), %rax
    movl $0, %ecx
.hll_loop:
    /* comp = SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]) */
    movsd -120(%rbp), %xmm0
    movsd -224(%rbp,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    movsd -264(%rbp,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -112(%rbp), %xmm1
    movsd -184(%rbp,%rcx,8), %xmm2
    subsd -144(%rbp,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    divsd -304(%rbp), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_loop
    jmp .riemann_end
    
.not_hll:
    /* if SL >= 0: F=FL */
    movsd -112(%rbp), %xmm0
    comisd .zero_const(%rip), %xmm0
    jb .sl_neg
    movq -40(%rbp), %rax
    movsd -224(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -232(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -240(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -248(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -256(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
.sl_neg:
    /* compute qs */
    movsd -72(%rbp), %xmm0
    mulsd -80(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1
    mulsd -56(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    subsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd -64(%rbp), %xmm0
    subsd -88(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    movsd -120(%rbp), %xmm2
    subsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    movsd -48(%rbp), %xmm2
    movsd -112(%rbp), %xmm3
    subsd -56(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp) /* qs */
    
    /* compute ps */
    movsd -48(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1   /* nL */
    mulsd %xmm1, %xmm0
    movsd -312(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -320(%rbp) /* ps */
    
    /* if qs >= 0 */
    movsd -312(%rbp), %xmm0
    comisd .zero_const(%rip), %xmm0
    jb .qs_neg
    
    /* S=SL, U=UL, FF=FL */
    movsd -112(%rbp), %xmm0
    movsd %xmm0, -328(%rbp) /* S */
    /* US[0] = UL[0]*nL/dL */
    movsd -144(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    /* US[1] = US[0]*qs */
    mulsd -312(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    /* US[2] = UL[2]*nL/dL */
    movsd -160(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)
    /* US[3] */
    movsd -168(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    /* US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL */
    movsd -176(%rbp), %xmm0
    movsd -112(%rbp), %xmm1
    subsd -56(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -112(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -320(%rbp), %xmm1
    mulsd -312(%rbp), %xmm1
    movsd -64(%rbp), %xmm2
    mulsd -56(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -112(%rbp), %xmm2
    subsd -312(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    /* set pointers for loop */
    leaq -144(%rbp), %rax   /* UL */
    leaq -224(%rbp), %rbx   /* FL */
    leaq -336(%rbp), %rcx   /* US */
    jmp .riemann_update
    
.qs_neg:
    /* check SR >= 0 */
    movsd -120(%rbp), %xmm0
    comisd .zero_const(%rip), %xmm0
    jb .sr_neg
    
    /* S=SR, U=UR, FF=FR */
    movsd -120(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)
    /* US[0] = UR[0]*nR/dR */
    movsd -184(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -336(%rbp)
    /* US[1] */
    mulsd -312(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)
    /* US[2] */
    movsd -200(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -352(%rbp)
    /* US[3] */
    movsd -208(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)
    /* US[4] */
    movsd -216(%rbp), %xmm0
    movsd -120(%rbp), %xmm1
    subsd -80(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd -120(%rbp), %xmm1
    subsd -312(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd -320(%rbp), %xmm1
    mulsd -312(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    mulsd -80(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd -120(%rbp), %xmm2
    subsd -312(%rbp), %xmm2
    divsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)
    leaq -184(%rbp), %rax   /* UR */
    leaq -264(%rbp), %rbx   /* FR */
    leaq -336(%rbp), %rcx   /* US */
    jmp .riemann_update
    
.sr_neg:
    /* F=FR */
    movq -40(%rbp), %rax
    movsd -264(%rbp), %xmm0
    movsd %xmm0, (%rax)
    movsd -272(%rbp), %xmm0
    movsd %xmm0, 8(%rax)
    movsd -280(%rbp), %xmm0
    movsd %xmm0, 16(%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 24(%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 32(%rax)
    jmp .riemann_end
    
.riemann_update:
    /* F[v] = FF[v] + S*(US[v]-U[v]) */
    movq -40(%rbp), %rdx
    xorl %ecx, %ecx
.update_loop:
    movsd (%rbx,%rcx,8), %xmm0
    movsd -328(%rbp), %xmm1
    movsd (%rcx,%rcx,1), %xmm2
    /* compute US[v]-U[v] */
    movsd (%rcx,%rcx,1), %xmm2
    subsd (%rax,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .update_loop
    
.riemann_end:
    addq $264, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.one_const: .double 1.0
.zero_const: .double 0.0
.half_const: .double 0.5
.p1: .double 0.1
.p3: .double 0.3
.p5: .double 0.5
.p6: .double 0.6
.p75: .double 0.75
.p85: .double 0.85
.p10: .double 0.10
.p25: .double 0.25
.p50: .double 0.50
.b13_12: .double 1.0833333333333333
.eps_const: .double 1e-99
.eps36: .double 1e-36
.abs_mask: .quad 0x7fffffffffffffff
.t2_6: .double 0.3333333333333333
.t5_6: .double 0.8333333333333334
.t11_6: .double 1.8333333333333333
.nm1_6: .double -0.16666666666666666
.nm7_6: .double -1.1666666666666667
.size spark_faceflux, .-spark_faceflux
.section .note.GNU-stack,"",@progbits
