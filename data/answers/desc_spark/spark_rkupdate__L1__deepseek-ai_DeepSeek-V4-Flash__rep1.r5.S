/* spark_rkupdate.S */
.globl spark_rkupdate

.text

/* void spark_rkupdate(long n, const double *s0, double *s,
                        const double *flux, double dt, double dx,
                        double c1, double c2, double c3,
                        double smalldens, double smalle) */

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp          /* Space for temporaries: U0[5], W[5], Us[5] + alignment */

    /* Arguments:
       rdi = n
       rsi = s0
       rdx = s
       rcx = flux
       xmm0 = dt
       xmm1 = dx
       xmm2 = c1
       xmm3 = c2
       xmm4 = c3
       xmm5 = smalldens
       xmm6 = smalle
    */

    /* Move arguments to preserved registers */
    movq    %rdi, %r12           /* n */
    movq    %rsi, %r13           /* s0 */
    movq    %rdx, %r14           /* s */
    movq    %rcx, %r15           /* flux */
    
    /* Keep double constants in xmm8-xmm14 */
    movsd   %xmm2, %xmm8         /* c1 */
    movsd   %xmm3, %xmm9         /* c2 */
    movsd   %xmm4, %xmm10        /* c3 */
    movsd   %xmm5, %xmm11        /* smalldens */
    movsd   %xmm6, %xmm12        /* smalle */
    
    /* Compute c3*dt/dx */
    divsd   %xmm1, %xmm0         /* xmm0 = dt/dx */
    mulsd   %xmm10, %xmm0        /* xmm0 = c3*dt/dx */
    movsd   %xmm0, %xmm13        /* save c3*dt/dx */
    
    movsd   .Lhalf(%rip), %xmm14 /* 0.5 */
    movsd   .Lnegone(%rip), %xmm15 /* -1.0 */
    
    /* Loop counter in rbx */
    xorq    %rbx, %rbx           /* i = 0 */
    
.Lloop:
    cmpq    %r12, %rbx
    jge     .Lend
    
    /* Compute offset = 6*i*8 = 48*i for s0 and s */
    movq    %rbx, %rax
    imulq   $48, %rax, %rax      /* byte offset for s0 and s */
    
    /* Layout in our stack frame (rbp-relative):
       rbp-128: U0[0..4] (5 doubles, 40 bytes)
       rbp-88:  W[0..4]  (5 doubles, 40 bytes)
       rbp-48:  Us[0..4] (5 doubles, 40 bytes)
       rbp-8:   padding / temp
    */
    
    /* Load s0[i] values and compute U0 */
    movsd   (%r13,%rax), %xmm0   /* rho0 */
    movsd   %xmm0, -128(%rbp)    /* U0[0] = rho0 */
    
    movsd   8(%r13,%rax), %xmm1  /* vx0 */
    movsd   %xmm0, -120(%rbp)    
    mulsd   %xmm1, %xmm1         /* vx0 * vx0 not needed, just want rho0*vx0 */
    /* Actually compute rho0*vx0 */
    movsd   -120(%rbp), %xmm5    /* load rho0 */
    mulsd   8(%r13,%rax), %xmm5  /* rho0 * vx0 */
    movsd   %xmm5, -120(%rbp)    /* U0[1] = rho0*vx0 */
    
    movsd   16(%r13,%rax), %xmm2 /* vy0 */
    movsd   %xmm0, -112(%rbp)
    movsd   -112(%rbp), %xmm5
    mulsd   %xmm2, %xmm5         /* rho0 * vy0 */
    movsd   %xmm5, -112(%rbp)    /* U0[2] = rho0*vy0 */
    
    movsd   24(%r13,%rax), %xmm3 /* vz0 */
    movsd   %xmm0, -104(%rbp)
    movsd   -104(%rbp), %xmm5
    mulsd   %xmm3, %xmm5         /* rho0 * vz0 */
    movsd   %xmm5, -104(%rbp)    /* U0[3] = rho0*vz0 */
    
    movsd   32(%r13,%rax), %xmm4 /* E0 */
    movsd   %xmm0, -96(%rbp)
    movsd   -96(%rbp), %xmm5
    mulsd   %xmm4, %xmm5         /* rho0 * E0 */
    movsd   %xmm5, -96(%rbp)     /* U0[4] = rho0*E0 */
    
    /* Load s[i] values and compute Us */
    movsd   (%r14,%rax), %xmm0   /* rho */
    movsd   %xmm0, -48(%rbp)     /* Us[0] = rho */
    
    movsd   %xmm0, -40(%rbp)
    movsd   -40(%rbp), %xmm5
    mulsd   8(%r14,%rax), %xmm5  /* rho * vx */
    movsd   %xmm5, -40(%rbp)     /* Us[1] = rho*vx */
    
    movsd   %xmm0, -32(%rbp)
    movsd   -32(%rbp), %xmm5
    mulsd   16(%r14,%rax), %xmm5 /* rho * vy */
    movsd   %xmm5, -32(%rbp)     /* Us[2] = rho*vy */
    
    movsd   %xmm0, -24(%rbp)
    movsd   -24(%rbp), %xmm5
    mulsd   24(%r14,%rax), %xmm5 /* rho * vz */
    movsd   %xmm5, -24(%rbp)     /* Us[3] = rho*vz */
    
    movsd   %xmm0, -16(%rbp)
    movsd   -16(%rbp), %xmm5
    mulsd   32(%r14,%rax), %xmm5 /* rho * E */
    movsd   %xmm5, -16(%rbp)     /* Us[4] = rho*E */
    
    /* Compute flux indices: flux[i] offset = 40*i, flux[i+1] = flux[i] + 40 */
    movq    %rbx, %rcx
    imulq   $40, %rcx, %rcx      /* byte offset for flux */
    leaq    (%r15,%rcx), %rsi    /* flux[i] */
    leaq    40(%rsi), %rdi       /* flux[i+1] */
    
    /* Compute W[k] for k=0..4 */
    xorq    %r8, %r8             /* k = 0 */
    
.Lkloop:
    movsd   (%rsi,%r8,8), %xmm0  /* flux[i][k] */
    movsd   (%rdi,%r8,8), %xmm1  /* flux[i+1][k] */
    subsd   %xmm0, %xmm1         /* flux[i+1][k] - flux[i][k] */
    mulsd   %xmm13, %xmm1        /* c3*dt/dx * diff */
    mulsd   %xmm15, %xmm1        /* negate */
    
    movsd   -128(%rbp,%r8,8), %xmm0  /* U0[k] */
    mulsd   %xmm8, %xmm0         /* c1*U0[k] */
    movsd   -48(%rbp,%r8,8), %xmm2  /* Us[k] */
    mulsd   %xmm9, %xmm2         /* c2*Us[k] */
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0         /* W[k] */
    movsd   %xmm0, -88(%rbp,%r8,8) /* store W[k] */
    
    incq    %r8
    cmpq    $5, %r8
    jl      .Lkloop
    
    /* Now compute final values */
    /* rho' = max(W[0], smalldens) */
    movsd   -88(%rbp), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, -48(%rbp)     /* store rho' in Us[0] position for later use */

    /* vx' = W[1]/rho' */
    movsd   -80(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, -40(%rbp)     /* store vx' in Us[1] position */

    /* vy' = W[2]/rho' */
    movsd   -72(%rbp), %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, -32(%rbp)     /* store vy' in Us[2] position */

    /* vz' = W[3]/rho' */
    movsd   -64(%rbp), %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, -24(%rbp)     /* store vz' in Us[3] position */

    /* E' = max(W[4]/rho', smalle) */
    movsd   -56(%rbp), %xmm4
    divsd   %xmm0, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, -16(%rbp)     /* store E' in Us[4] position */

    /* Store to s[i] */
    movq    %rbx, %rax
    imulq   $48, %rax, %rax

    movsd   -48(%rbp), %xmm5
    movsd   %xmm5, (%r14,%rax)   /* density */
    
    movsd   -40(%rbp), %xmm5
    movsd   %xmm5, 8(%r14,%rax)  /* vx' */
    
    movsd   -32(%rbp), %xmm5
    movsd   %xmm5, 16(%r14,%rax) /* vy' */
    
    movsd   -24(%rbp), %xmm5
    movsd   %xmm5, 24(%r14,%rax) /* vz' */
    
    movsd   -16(%rbp), %xmm5
    movsd   %xmm5, 32(%r14,%rax) /* E' */
    
    /* Compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd   -40(%rbp), %xmm0     /* vx' */
    mulsd   %xmm0, %xmm0         /* vx'^2 */
    movsd   -32(%rbp), %xmm1     /* vy' */
    mulsd   %xmm1, %xmm1         /* vy'^2 */
    movsd   -24(%rbp), %xmm2     /* vz' */
    mulsd   %xmm2, %xmm2         /* vz'^2 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0        /* 0.5 * sum */
    movsd   -16(%rbp), %xmm1     /* E' */
    subsd   %xmm0, %xmm1         /* E' - 0.5*sum */
    maxsd   %xmm12, %xmm1        /* max with smalle */
    movsd   %xmm1, 40(%r14,%rax) /* e' */
    
    incq    %rbx
    jmp     .Lloop
    
.Lend:
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
.Lnegone:
    .double -1.0
