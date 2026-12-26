.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi=n, rsi=s0, rdx=s, rcx=flux, xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2 */
    mov 48(%rbp), %r8       /* c3 */
    mov 56(%rbp), %r9       /* smalldens */
    mov 64(%rbp), %r10      /* smalle */
    
    /* Compute -c3*dt/dx and store constants */
    movsd %xmm0, -8(%rbp)   /* dt */
    movsd %xmm1, -16(%rbp)  /* dx */
    movsd %xmm2, -24(%rbp)  /* c1 */
    movsd %xmm3, -32(%rbp)  /* c2 */
    movq %r8, %xmm4
    movsd %xmm4, -40(%rbp)  /* c3 */
    movq %r9, %xmm4
    movsd %xmm4, -48(%rbp)  /* smalldens */
    movq %r10, %xmm4
    movsd %xmm4, -56(%rbp)  /* smalle */
    
    xor %r11, %r11          /* i = 0 */
    
.cell_loop:
    cmp %r11, %rdi
    jle .done
    
    /* Calculate offsets */
    mov %r11, %rax
    imul $48, %rax          /* 6*8 bytes per cell in s arrays */
    mov %r11, %r12
    imul $40, %r12          /* 5*8 bytes per face in flux */
    
    /* Load s0[i] */
    movsd (%rsi,%rax), %xmm4        /* rho0 */
    movsd 8(%rsi,%rax), %xmm5       /* vx0 */
    movsd 16(%rsi,%rax), %xmm6      /* vy0 */
    movsd 24(%rsi,%rax), %xmm7      /* vz0 */
    movsd 32(%rsi,%rax), %xmm8      /* E0 */
    
    /* Load s[i] */
    movsd (%rdx,%rax), %xmm9        /* rho */
    movsd 8(%rdx,%rax), %xmm10      /* vx */
    movsd 16(%rdx,%rax), %xmm11     /* vy */
    movsd 24(%rdx,%rax), %xmm12     /* vz */
    movsd 32(%rdx,%rax), %xmm13     /* E */
    
    /* Store on stack for processing */
    movsd %xmm4, -64(%rbp)
    movsd %xmm5, -72(%rbp)
    movsd %xmm6, -80(%rbp)
    movsd %xmm7, -88(%rbp)
    movsd %xmm8, -96(%rbp)
    movsd %xmm9, -104(%rbp)
    movsd %xmm10, -112(%rbp)
    movsd %xmm11, -120(%rbp)
    movsd %xmm12, -128(%rbp)
    
    /* W[0] = c1*U0[0] + c2*Us[0] + correction */
    movsd -24(%rbp), %xmm0  /* c1 */
    mulsd %xmm4, %xmm0      /* c1*rho0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    mulsd %xmm9, %xmm1      /* c2*rho */
    addsd %xmm1, %xmm0
    
    movsd -40(%rbp), %xmm1  /* c3 */
    movsd -8(%rbp), %xmm2   /* dt */
    mulsd %xmm2, %xmm1
    movsd -16(%rbp), %xmm2  /* dx */
    divsd %xmm2, %xmm1      /* c3*dt/dx */
    
    movsd (%rcx,%r12), %xmm2        /* flux[i][0] */
    mov %r12, %rbx
    add $40, %rbx
    movsd (%rcx,%rbx), %xmm3        /* flux[i+1][0] */
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, -64(%rbp)          /* W[0] */
    
    /* Similar for W[1], W[2], W[3], W[4] */
    movsd -24(%rbp), %xmm0
    movapd %xmm4, %xmm2
    mulsd -72(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -32(%rbp), %xmm2
    movapd %xmm9, %xmm3
    mulsd -112(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd 8(%rcx,%r12), %xmm2
    mov %r12, %rbx
    add $40, %rbx
    movsd 8(%rcx,%rbx), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, -72(%rbp)          /* W[1] */
    
    movsd -24(%rbp), %xmm0
    movapd %xmm4, %xmm2
    mulsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -32(%rbp), %xmm2
    movapd %xmm9, %xmm3
    mulsd -120(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd 16(%rcx,%r12), %xmm2
    mov %r12, %rbx
    add $40, %rbx
    movsd 16(%rcx,%rbx), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, -80(%rbp)          /* W[2] */
    
    movsd -24(%rbp), %xmm0
    movapd %xmm4, %xmm2
    mulsd -88(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -32(%rbp), %xmm2
    movapd %xmm9, %xmm3
    mulsd -128(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd 24(%rcx,%r12), %xmm2
    mov %r12, %rbx
    add $40, %rbx
    movsd 24(%rcx,%rbx), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, -88(%rbp)          /* W[3] */
    
    movsd -24(%rbp), %xmm0
    movapd %xmm4, %xmm2
    mulsd -96(%rbp), %xmm2
    mulsd %xmm2, %xmm0
    movsd -32(%rbp), %xmm2
    movapd %xmm9, %xmm3
    mulsd %xmm13, %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    
    movsd 32(%rcx,%r12), %xmm2
    mov %r12, %rbx
    add $40, %rbx
    movsd 32(%rcx,%rbx), %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm0
    movsd %xmm0, -96(%rbp)          /* W[4] */
    
    /* rho' = max(W[0], smalldens) */
    movsd -64(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp)         /* rho' */
    
    /* vx' = W[1] / rho' */
    movsd -72(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -112(%rbp)         /* vx' */
    
    /* vy' = W[2] / rho' */
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)         /* vy' */
    
    /* vz' = W[3] / rho' */
    movsd -88(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -128(%rbp)         /* vz' */
    
    /* E' = max(W[4] / rho', smalle) */
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -96(%rbp)          /* E' */
    
    /* e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) */
    movsd -112(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -120(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    movsd .half_const(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    subsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    
    /* Store results to s[i] */
    mov %r11, %rax
    imul $48, %rax
    movsd -104(%rbp), %xmm0
    movsd %xmm0, (%rdx,%rax)
    movsd -112(%rbp), %xmm0
    movsd %xmm0, 8(%rdx,%rax)
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 16(%rdx,%rax)
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 24(%rdx,%rax)
    movsd -96(%rbp), %xmm0
    movsd %xmm0, 32(%rdx,%rax)
    movsd %xmm1, 40(%rdx,%rax)
    
    inc %r11
    jmp .cell_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .data
.half_const:
    .double 0.5
