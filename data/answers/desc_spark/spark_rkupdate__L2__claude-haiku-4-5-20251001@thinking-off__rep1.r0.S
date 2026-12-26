.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    /* Arguments:
       rdi = n, rsi = s0, rdx = s, rcx = flux
       xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
       xmm5 = smalldens, xmm6 = smalle
    */
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = s0 */
    mov %rdx, %r14           /* r14 = s */
    mov %rcx, %r15           /* r15 = flux */
    
    /* Store parameters on stack */
    movsd %xmm0, -8(%rbp)    /* dt */
    movsd %xmm1, -16(%rbp)   /* dx */
    movsd %xmm2, -24(%rbp)   /* c1 */
    movsd %xmm3, -32(%rbp)   /* c2 */
    movsd %xmm4, -40(%rbp)   /* c3 */
    movsd %xmm5, -48(%rbp)   /* smalldens */
    movsd %xmm6, -56(%rbp)   /* smalle */
    
    /* Compute 1/dx */
    movsd %xmm1, %xmm7
    mov $1, %eax
    cvtsi2sd %eax, %xmm8
    divsd %xmm7, %xmm8       /* xmm8 = 1/dx */
    movsd %xmm8, -64(%rbp)
    
    /* Compute theta = c3 * dt */
    movsd %xmm4, %xmm9
    mulsd %xmm0, %xmm9
    movsd %xmm9, -72(%rbp)   /* theta */
    
    xor %rbx, %rbx           /* i = 0 */

.loop_i:
    cmp %r12, %rbx
    jge .loop_end
    
    /* Offset for cell i */
    mov %rbx, %rax
    imul $48, %rax           /* 6 * 8 bytes */
    
    /* Load s0[6*i:6*i+5] */
    movsd (%r13,%rax), %xmm0     /* rho0 */
    movsd 8(%r13,%rax), %xmm1    /* vx0 */
    movsd 16(%r13,%rax), %xmm2   /* vy0 */
    movsd 24(%r13,%rax), %xmm3   /* vz0 */
    movsd 32(%r13,%rax), %xmm4   /* q0 */
    
    /* Load s[6*i:6*i+5] */
    movsd (%r14,%rax), %xmm5     /* rhos */
    movsd 8(%r14,%rax), %xmm6    /* vxs */
    movsd 16(%r14,%rax), %xmm7   /* vys */
    movsd 24(%r14,%rax), %xmm8   /* vzs */
    movsd 32(%r14,%rax), %xmm9   /* qs */
    
    /* Store on local stack area */
    movsd %xmm0, -80(%rbp)    /* rho0 */
    movsd %xmm1, -88(%rbp)    /* vx0 */
    movsd %xmm2, -96(%rbp)    /* vy0 */
    movsd %xmm3, -104(%rbp)   /* vz0 */
    movsd %xmm4, -112(%rbp)   /* q0 */
    movsd %xmm5, -120(%rbp)   /* rhos */
    movsd %xmm6, -128(%rbp)   /* vxs */
    movsd %xmm7, -136(%rbp)   /* vys */
    movsd %xmm8, -144(%rbp)   /* vzs */
    movsd %xmm9, -152(%rbp)   /* qs */
    
    sub $80, %rsp
    
    /* Load fluxes */
    mov %rbx, %rax
    imul $40, %rax           /* 5 * 8 bytes per face */
    
    /* F- (flux at face i) */
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    movsd 16(%r15,%rax), %xmm2
    movsd 24(%r15,%rax), %xmm3
    movsd 32(%r15,%rax), %xmm4
    
    movsd %xmm0, -8(%rsp)
    movsd %xmm1, -16(%rsp)
    movsd %xmm2, -24(%rsp)
    movsd %xmm3, -32(%rsp)
    movsd %xmm4, -40(%rsp)
    
    /* F+ (flux at face i+1) */
    mov %rbx, %rax
    add $1, %rax
    imul $40, %rax
    
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    movsd 16(%r15,%rax), %xmm2
    movsd 24(%r15,%rax), %xmm3
    movsd 32(%r15,%rax), %xmm4
    
    movsd %xmm0, -48(%rsp)
    movsd %xmm1, -56(%rsp)
    movsd %xmm2, -64(%rsp)
    movsd %xmm3, -72(%rsp)
    movsd %xmm4, -80(%rsp)
    
    /* Compute DF = (F+ - F-)/dx */
    movsd -48(%rsp), %xmm0
    subsd -8(%rsp), %xmm0
    movsd -64(%rbp), %xmm10
    mulsd %xmm10, %xmm0
    movsd %xmm0, -88(%rsp)   /* DF[0] */
    
    movsd -56(%rsp), %xmm1
    subsd -16(%rsp), %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm1, -96(%rsp)   /* DF[1] */
    
    movsd -64(%rsp), %xmm2
    subsd -24(%rsp), %xmm2
    mulsd %xmm10, %xmm2
    movsd %xmm2, -104(%rsp)  /* DF[2] */
    
    movsd -72(%rsp), %xmm3
    subsd -32(%rsp), %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, -112(%rsp)  /* DF[3] */
    
    movsd -80(%rsp), %xmm4
    subsd -40(%rsp), %xmm4
    mulsd %xmm10, %xmm4
    movsd %xmm4, -120(%rsp)  /* DF[4] */
    
    /* Compute U = a*U0 + b*Us - theta*DF */
    movsd -24(%rbp), %xmm5   /* c1 */
    movsd -32(%rbp), %xmm6   /* c2 */
    
    /* rho~ = c1*rho0 + c2*rhos - theta*DF[0] */
    movsd -80(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm2
    movsd -88(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    movsd %xmm0, -128(%rsp)  /* rho~ */
    
    /* m~x = c1*rho0*vx0 + c2*rhos*vxs - theta*DF[1] */
    movsd -80(%rbp), %xmm0
    mulsd -88(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -128(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm2
    movsd -96(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    movsd %xmm0, -136(%rsp)  /* m~x */
    
    /* m~y */
    movsd -80(%rbp), %xmm0
    mulsd -96(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -136(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm2
    movsd -104(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    movsd %xmm0, -144(%rsp)  /* m~y */
    
    /* m~z */
    movsd -80(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -144(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm2
    movsd -112(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    movsd %xmm0, -152(%rsp)  /* m~z */
    
    /* E~ = c1*rho0*q0 + c2*rhos*qs - theta*DF[4] */
    movsd -80(%rbp), %xmm0
    mulsd -112(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd -152(%rbp), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -72(%rbp), %xmm2
    movsd -120(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm0
    movsd %xmm0, -160(%rsp)  /* E~ */
    
    /* rho+ = max(rho~, smalldens) */
    movsd -128(%rsp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -168(%rsp)  /* rho+ */
    
    /* u+ = m~ / rho+ */
    movsd -136(%rsp), %xmm0
    divsd -168(%rsp), %xmm0
    movsd %xmm0, -176(%rsp)  /* ux+ */
    
    movsd -144(%rsp), %xmm0
    divsd -168(%rsp), %xmm0
    movsd %xmm0, -184(%rsp)  /* uy+ */
    
    movsd -152(%rsp), %xmm0
    divsd -168(%rsp), %xmm0
    movsd %xmm0, -192(%rsp)  /* uz+ */
    
    /* q+ = E~ / rho+ */
    movsd -160(%rsp), %xmm0
    divsd -168(%rsp), %xmm0
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -200(%rsp)  /* q+ */
    
    /* k+ = 0.5 * (ux+^2 + uy+^2 + uz+^2) */
    movsd -176(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -184(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -192(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mov $2, %eax
    cvtsi2sd %eax, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -208(%rsp)  /* k+ */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd -200(%rsp), %xmm0
    subsd -208(%rsp), %xmm0
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -216(%rsp)  /* e+ */
    
    /* Store results in s[6*i:6*i+5] */
    mov %rbx, %rax
    imul $48, %rax
    
    movsd -168(%rsp), %xmm0
    movsd %xmm0, (%r14,%rax)
    
    movsd -176(%rsp), %xmm0
    movsd %xmm0, 8(%r14,%rax)
    
    movsd -184(%rsp), %xmm0
    movsd %xmm0, 16(%r14,%rax)
    
    movsd -192(%rsp), %xmm0
    movsd %xmm0, 24(%r14,%rax)
    
    movsd -200(%rsp), %xmm0
    movsd %xmm0, 32(%r14,%rax)
    
    movsd -216(%rsp), %xmm0
    movsd %xmm0, 40(%r14,%rax)
    
    add $80, %rsp
    
    inc %rbx
    jmp .loop_i

.loop_end:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
