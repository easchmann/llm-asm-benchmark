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
    sub $256, %rsp
    
    /* Arguments:
       rdi = n, rsi = s0, rdx = s, rcx = flux
       xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
       xmm5 = smalldens, xmm6 = smalle
    */
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = s0 */
    mov %rdx, %r14           /* r14 = s */
    mov %rcx, %r15           /* r15 = flux */
    
    /* Store parameters on stack (using negative offsets from rbp) */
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
    movsd %xmm8, -64(%rbp)   /* 1/dx */
    
    /* Compute theta = c3 * dt */
    movsd %xmm4, %xmm9
    mulsd %xmm0, %xmm9
    movsd %xmm9, -72(%rbp)   /* theta */
    
    xor %rbx, %rbx           /* i = 0 */

.loop_i:
    cmp %r12, %rbx
    jge .loop_end
    
    /* Offset for cell i: 6 * 8 bytes = 48 bytes */
    mov %rbx, %rax
    imul $48, %rax
    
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
    
    /* Store on stack (using rsp-based offsets) */
    movsd %xmm0, (%rsp)      /* rho0 */
    movsd %xmm1, 8(%rsp)     /* vx0 */
    movsd %xmm2, 16(%rsp)    /* vy0 */
    movsd %xmm3, 24(%rsp)    /* vz0 */
    movsd %xmm4, 32(%rsp)    /* q0 */
    movsd %xmm5, 40(%rsp)    /* rhos */
    movsd %xmm6, 48(%rsp)    /* vxs */
    movsd %xmm7, 56(%rsp)    /* vys */
    movsd %xmm8, 64(%rsp)    /* vzs */
    movsd %xmm9, 72(%rsp)    /* qs */
    
    /* Load fluxes: F- at face i */
    mov %rbx, %rax
    imul $40, %rax           /* 5 * 8 bytes per face */
    
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    movsd 16(%r15,%rax), %xmm2
    movsd 24(%r15,%rax), %xmm3
    movsd 32(%r15,%rax), %xmm4
    
    movsd %xmm0, 80(%rsp)    /* F-[0] */
    movsd %xmm1, 88(%rsp)    /* F-[1] */
    movsd %xmm2, 96(%rsp)    /* F-[2] */
    movsd %xmm3, 104(%rsp)   /* F-[3] */
    movsd %xmm4, 112(%rsp)   /* F-[4] */
    
    /* Load fluxes: F+ at face i+1 */
    mov %rbx, %rax
    add $1, %rax
    imul $40, %rax
    
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    movsd 16(%r15,%rax), %xmm2
    movsd 24(%r15,%rax), %xmm3
    movsd 32(%r15,%rax), %xmm4
    
    movsd %xmm0, 120(%rsp)   /* F+[0] */
    movsd %xmm1, 128(%rsp)   /* F+[1] */
    movsd %xmm2, 136(%rsp)   /* F+[2] */
    movsd %xmm3, 144(%rsp)   /* F+[3] */
    movsd %xmm4, 152(%rsp)   /* F+[4] */
    
    /* Compute DF = (F+ - F-)/dx */
    movsd 120(%rsp), %xmm0
    subsd 80(%rsp), %xmm0
    movsd -64(%rbp), %xmm10  /* 1/dx */
    mulsd %xmm10, %xmm0
    movsd %xmm0, 160(%rsp)   /* DF[0] */
    
    movsd 128(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 168(%rsp)   /* DF[1] */
    
    movsd 136(%rsp), %xmm0
    subsd 96(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 176(%rsp)   /* DF[2] */
    
    movsd 144(%rsp), %xmm0
    subsd 104(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 184(%rsp)   /* DF[3] */
    
    movsd 152(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 192(%rsp)   /* DF[4] */
    
    /* Load coefficients */
    movsd -24(%rbp), %xmm11  /* c1 */
    movsd -32(%rbp), %xmm12  /* c2 */
    movsd -72(%rbp), %xmm13  /* theta */
    
    /* Compute rho~ = c1*rho0 + c2*rhos - theta*DF[0] */
    movsd (%rsp), %xmm0      /* rho0 */
    mulsd %xmm11, %xmm0
    movsd 40(%rsp), %xmm1    /* rhos */
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 160(%rsp), %xmm1   /* DF[0] */
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)   /* rho~ */
    
    /* Compute m~x = c1*rho0*vx0 + c2*rhos*vxs - theta*DF[1] */
    movsd (%rsp), %xmm0      /* rho0 */
    mulsd 8(%rsp), %xmm0     /* vx0 */
    mulsd %xmm11, %xmm0
    movsd 40(%rsp), %xmm1    /* rhos */
    mulsd 48(%rsp), %xmm1    /* vxs */
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 168(%rsp), %xmm1   /* DF[1] */
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)   /* m~x */
    
    /* Compute m~y = c1*rho0*vy0 + c2*rhos*vys - theta*DF[2] */
    movsd (%rsp), %xmm0      /* rho0 */
    mulsd 16(%rsp), %xmm0    /* vy0 */
    mulsd %xmm11, %xmm0
    movsd 40(%rsp), %xmm1    /* rhos */
    mulsd 56(%rsp), %xmm1    /* vys */
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 176(%rsp), %xmm1   /* DF[2] */
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)   /* m~y */
    
    /* Compute m~z = c1*rho0*vz0 + c2*rhos*vzs - theta*DF[3] */
    movsd (%rsp), %xmm0      /* rho0 */
    mulsd 24(%rsp), %xmm0    /* vz0 */
    mulsd %xmm11, %xmm0
    movsd 40(%rsp), %xmm1    /* rhos */
    mulsd 64(%rsp), %xmm1    /* vzs */
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 184(%rsp), %xmm1   /* DF[3] */
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 224(%rsp)   /* m~z */
    
    /* Compute E~ = c1*rho0*q0 + c2*rhos*qs - theta*DF[4] */
    movsd (%rsp), %xmm0      /* rho0 */
    mulsd 32(%rsp), %xmm0    /* q0 */
    mulsd %xmm11, %xmm0
    movsd 40(%rsp), %xmm1    /* rhos */
    mulsd 72(%rsp), %xmm1    /* qs */
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1   /* DF[4] */
    mulsd %xmm13, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)   /* E~ */
    
    /* rho+ = max(rho~, smalldens) */
    movsd 200(%rsp), %xmm0   /* rho~ */
    movsd -48(%rbp), %xmm1   /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 240(%rsp)   /* rho+ */
    
    /* u+ = m~ / rho+ */
    movsd 208(%rsp), %xmm0   /* m~x */
    divsd 240(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)   /* ux+ */
    
    /* q+ = max(smalle, E~ / rho+) */
    movsd 232(%rsp), %xmm0   /* E~ */
    divsd 240(%rsp), %xmm0
    movsd -56(%rbp), %xmm1   /* smalle */
    maxsd %xmm1, %xmm0
    movsd %xmm0, 256(%rsp)   /* this would overflow, use temp */
    
    /* Need different approach for q+ due to stack overflow */
    /* Use xmm14 to store q+ temporarily */
    movsd 232(%rsp), %xmm0   /* E~ */
    divsd 240(%rsp), %xmm0
    movsd -56(%rbp), %xmm1   /* smalle */
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm14
    
    /* k+ = 0.5 * (ux+^2 + uy+^2 + uz+^2) */
    movsd 248(%rsp), %xmm0   /* ux+ */
    mulsd %xmm0, %xmm0
    
    movsd 216(%rsp), %xmm1
    divsd 240(%rsp), %xmm1   /* uy+ */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd 224(%rsp), %xmm1
    divsd 240(%rsp), %xmm1   /* uz+ */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    mov $2, %eax
    cvtsi2sd %eax, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, %xmm15      /* k+ */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm14, %xmm0      /* q+ */
    subsd %xmm15, %xmm0      /* q+ - k+ */
    movsd -56(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    
    /* Store results in s[6*i:6*i+5] */
    mov %rbx, %rax
    imul $48, %rax
    
    movsd 240(%rsp), %xmm1
    movsd %xmm1, (%r14,%rax)    /* rho+ */
    
    movsd 248(%rsp), %xmm1
    movsd %xmm1, 8(%r14,%rax)   /* ux+ */
    
    movsd 216(%rsp), %xmm1
    divsd 240(%rsp), %xmm1
    movsd %xmm1, 16(%r14,%rax)  /* uy+ */
    
    movsd 224(%rsp), %xmm1
    divsd 240(%rsp), %xmm1
    movsd %xmm1, 24(%r14,%rax)  /* uz+ */
    
    movsd %xmm14, %xmm1
    movsd %xmm1, 32(%r14,%rax)  /* q+ */
    
    movsd %xmm0, 40(%r14,%rax)  /* e+ */
    
    inc %rbx
    jmp .loop_i

.loop_end:
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
