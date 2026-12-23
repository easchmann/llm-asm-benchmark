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
    subq    $88, %rsp           /* Space for W[5] (40 bytes) + U0[5] (40 bytes) + alignment */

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
    
    /* Keep double constants in xmm registers */
    movsd   %xmm2, %xmm8         /* c1 */
    movsd   %xmm3, %xmm9         /* c2 */
    movsd   %xmm4, %xmm10        /* c3 */
    movsd   %xmm5, %xmm11        /* smalldens */
    movsd   %xmm6, %xmm12        /* smalle */
    
    /* Compute dt/dx */
    divsd   %xmm1, %xmm0         /* xmm0 = dt/dx */
    mulsd   %xmm10, %xmm0        /* xmm0 = c3 * dt/dx */
    movsd   %xmm0, %xmm13        /* save c3*dt/dx */
    
    /* Load constant 0.5 */
    movsd   .Lhalf(%rip), %xmm14 /* 0.5 */
    
    /* Loop counter in rbx */
    xorq    %rbx, %rbx           /* i = 0 */
    
.Lloop:
    cmpq    %r12, %rbx
    jge     .Lend
    
    /* Compute offset = 6*i */
    movq    %rbx, %rax
    imulq   $6, %rax, %rax
    shlq    $3, %rax             /* offset in bytes = 48*i */
    
    /* Load s0[i] values and compute U0 */
    movsd   (%r13,%rax), %xmm0   /* rho0 */
    movsd   %xmm0, 40(%rsp)      /* U0[0] = rho0 */
    
    movsd   8(%r13,%rax), %xmm1  /* vx0 */
    movsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, 48(%rsp)     /* U0[1] = rho0*vx0 */
    
    movsd   16(%r13,%rax), %xmm2 /* vy0 */
    movsd   %xmm0, %xmm15
    mulsd   %xmm2, %xmm15
    movsd   %xmm15, 56(%rsp)     /* U0[2] = rho0*vy0 */
    
    movsd   24(%r13,%rax), %xmm3 /* vz0 */
    movsd   %xmm0, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, 64(%rsp)     /* U0[3] = rho0*vz0 */
    
    movsd   32(%r13,%rax), %xmm4 /* E0 */
    movsd   %xmm0, %xmm15
    mulsd   %xmm4, %xmm15
    movsd   %xmm15, 72(%rsp)     /* U0[4] = rho0*E0 */
    
    /* Load s[i] values and compute Us */
    movsd   (%r14,%rax), %xmm0   /* rho */
    movsd   %xmm0, %xmm15
    mulsd   8(%r14,%rax), %xmm15
    movsd   %xmm15, 80(%rsp)     /* Us[1] = rho*vx */
    
    movsd   %xmm0, %xmm15
    mulsd   16(%r14,%rax), %xmm15
    movsd   %xmm15, 88(%rsp)     /* Us[2] = rho*vy */
    
    movsd   %xmm0, %xmm15
    mulsd   24(%r14,%rax), %xmm15
    movsd   %xmm15, 96(%rsp)     /* Us[3] = rho*vz */
    
    movsd   %xmm0, %xmm15
    mulsd   32(%r14,%rax), %xmm15
    movsd   %xmm15, 104(%rsp)    /* Us[4] = rho*E */
    movsd   %xmm0, 0(%rsp)       /* Us[0] = rho */
    
    /* Compute flux indices */
    movq    %rbx, %rcx           /* i */
    imulq   $5, %rcx, %rcx
    shlq    $3, %rcx             /* 40*i bytes offset into flux */
    leaq    (%r15,%rcx), %rsi    /* flux[i] */
    leaq    40(%rsi), %rdi       /* flux[i+1] = flux[i] + 5*8 = +40 */
    
    /* Compute W[k] for k=0..4 */
    xorq    %r8, %r8             /* k = 0 */
    
.Lkloop:
    movsd   (%rsi,%r8,8), %xmm0  /* flux[i][k] */
    movsd   (%rdi,%r8,8), %xmm1  /* flux[i+1][k] */
    subsd   %xmm0, %xmm1         /* flux[i+1][k] - flux[i][k] */
    mulsd   %xmm13, %xmm1        /* c3*dt/dx * diff */
    mulsd   .Lnegone(%rip), %xmm1 /* negate */
    
    movsd   40(%rsp,%r8,8), %xmm0  /* U0[k] */
    mulsd   %xmm8, %xmm0         /* c1*U0[k] */
    movsd   0(%rsp,%r8,8), %xmm2  /* Us[k] */
    mulsd   %xmm9, %xmm2         /* c2*Us[k] */
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0         /* W[k] */
    movsd   %xmm0, 8(%rsp,%r8,8) /* store W[k] */
    
    incq    %r8
    cmpq    $5, %r8
    jl      .Lkloop
    
    /* Now compute final values */
    /* rho' = max(W[0], smalldens) */
    movsd   8(%rsp), %xmm0
    maxsd   %xmm11, %xmm0
    movsd   %xmm0, 0(%rsp)       /* store rho' */

    /* vx' = W[1]/rho' */
    movsd   16(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%rsp)       /* store vx' */

    /* vy' = W[2]/rho' */
    movsd   24(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, 16(%rsp)      /* store vy' */

    /* vz' = W[3]/rho' */
    movsd   32(%rsp), %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, 24(%rsp)      /* store vz' */

    /* E' = max(W[4]/rho', smalle) */
    movsd   40(%rsp), %xmm4
    divsd   %xmm0, %xmm4
    maxsd   %xmm12, %xmm4
    movsd   %xmm4, 32(%rsp)      /* store E' */

    /* Store to s[i] */
    movq    %rbx, %rax
    imulq   $6, %rax, %rax
    shlq    $3, %rax

    movsd   0(%rsp), %xmm5
    movsd   %xmm5, (%r14,%rax)   /* density */
    
    movsd   8(%rsp), %xmm5
    movsd   %xmm5, 8(%r14,%rax)  /* vx' */
    
    movsd   16(%rsp), %xmm5
    movsd   %xmm5, 16(%r14,%rax) /* vy' */
    
    movsd   24(%rsp), %xmm5
    movsd   %xmm5, 24(%r14,%rax) /* vz' */
    
    movsd   32(%rsp), %xmm5
    movsd   %xmm5, 32(%r14,%rax) /* E' */
    
    /* Compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle) */
    movsd   8(%rsp), %xmm0       /* vx' */
    mulsd   %xmm0, %xmm0         /* vx'^2 */
    movsd   16(%rsp), %xmm1      /* vy' */
    mulsd   %xmm1, %xmm1         /* vy'^2 */
    movsd   24(%rsp), %xmm2      /* vz' */
    mulsd   %xmm2, %xmm2         /* vz'^2 */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm14, %xmm0        /* 0.5 * sum */
    movsd   32(%rsp), %xmm1      /* E' */
    subsd   %xmm0, %xmm1         /* E' - 0.5*sum */
    maxsd   %xmm12, %xmm1        /* max with smalle */
    movsd   %xmm1, 40(%r14,%rax) /* e' */
    
    incq    %rbx
    jmp     .Lloop
    
.Lend:
    addq    $88, %rsp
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
