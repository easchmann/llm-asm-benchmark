.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp
    push %rbx
    push %r12
    
    /* Parameters:
       rdi=n, rsi=s0, rdx=s, rcx=flux
       xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2
       xmm4=c3, xmm5=smalldens, xmm6=smalle (on stack: 16(%rbp), 24(%rbp), 32(%rbp))
    */
    
    /* Store constants on stack for easy access */
    movsd %xmm0, -8(%rbp)   /* dt */
    movsd %xmm1, -16(%rbp)  /* dx */
    movsd %xmm2, -24(%rbp)  /* c1 */
    movsd %xmm3, -32(%rbp)  /* c2 */
    movsd %xmm4, -40(%rbp)  /* c3 */
    movsd %xmm5, -48(%rbp)  /* smalldens */
    movsd %xmm6, -56(%rbp)  /* smalle */
    
    xor %r11, %r11          /* i = 0 */
    
.cell_loop:
    cmp %r11, %rdi
    jge .done
    
    /* Calculate offsets */
    mov %r11, %rax
    imul $48, %rax          /* 6*8 bytes per cell in s arrays */
    mov %r11, %r12
    imul $40, %r12          /* 5*8 bytes per face in flux */
    
    /* Load s0[i]: rho0, vx0, vy0, vz0, E0 */
    movsd (%rsi,%rax), %xmm4        /* rho0 */
    movsd 8(%rsi,%rax), %xmm5       /* vx0 */
    movsd 16(%rsi,%rax), %xmm6      /* vy0 */
    movsd 24(%rsi,%rax), %xmm7      /* vz0 */
    movsd 32(%rsi,%rax), %xmm8      /* E0 */
    
    /* Load s[i]: rho, vx, vy, vz, E */
    movsd (%rdx,%rax), %xmm9        /* rho */
    movsd 8(%rdx,%rax), %xmm10      /* vx */
    movsd 16(%rdx,%rax), %xmm11     /* vy */
    movsd 24(%rdx,%rax), %xmm12     /* vz */
    movsd 32(%rdx,%rax), %xmm13     /* E */
    
    /* Precompute -c3*dt/dx */
    movsd -40(%rbp), %xmm0  /* c3 */
    movsd -8(%rbp), %xmm1   /* dt */
    mulsd %xmm1, %xmm0      /* c3*dt */
    movsd -16(%rbp), %xmm1  /* dx */
    divsd %xmm1, %xmm0      /* c3*dt/dx */
    xorpd %xmm1, %xmm1      /* xmm1 = 0 */
    subsd %xmm0, %xmm1      /* xmm1 = -c3*dt/dx */
    movsd %xmm1, -64(%rbp)  /* store for later use */
    
    /* W[0] = c1*U0[0] + c2*Us[0] - (dt/dx)*(flux[i+1][0] - flux[i][0]) */
    movsd -24(%rbp), %xmm0  /* c1 */
    mulsd %xmm4, %xmm0      /* c1*rho0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    mulsd %xmm9, %xmm1      /* c2*rho */
    addsd %xmm1, %xmm0
    
    movsd (%rcx,%r12), %xmm1        /* flux[i][0] */
    movsd 40(%rcx,%r12), %xmm2      /* flux[i+1][0] */
    subsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -72(%rbp)          /* W[0] */
    
    /* W[1] = c1*rho0*vx0 + c2*rho*vx - (dt/dx)*(flux[i+1][1] - flux[i][1]) */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd %xmm4, %xmm1      /* rho0 */
    mulsd %xmm1, %xmm0      /* c1*rho0 */
    mulsd %xmm5, %xmm0      /* c1*rho0*vx0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd %xmm9, %xmm2      /* rho */
    mulsd %xmm2, %xmm1      /* c2*rho */
    mulsd %xmm10, %xmm1     /* c2*rho*vx */
    addsd %xmm1, %xmm0
    
    movsd 8(%rcx,%r12), %xmm1       /* flux[i][1] */
    movsd 48(%rcx,%r12), %xmm2      /* flux[i+1][1] */
    subsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -80(%rbp)          /* W[1] */
    
    /* W[2] = c1*rho0*vy0 + c2*rho*vy - (dt/dx)*(flux[i+1][2] - flux[i][2]) */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd %xmm4, %xmm1      /* rho0 */
    mulsd %xmm1, %xmm0      /* c1*rho0 */
    mulsd %xmm6, %xmm0      /* c1*rho0*vy0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd %xmm9, %xmm2      /* rho */
    mulsd %xmm2, %xmm1      /* c2*rho */
    mulsd %xmm11, %xmm1     /* c2*rho*vy */
    addsd %xmm1, %xmm0
    
    movsd 16(%rcx,%r12), %xmm1      /* flux[i][2] */
    movsd 56(%rcx,%r12), %xmm2      /* flux[i+1][2] */
    subsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -88(%rbp)          /* W[2] */
    
    /* W[3] = c1*rho0*vz0 + c2*rho*vz - (dt/dx)*(flux[i+1][3] - flux[i][3]) */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd %xmm4, %xmm1      /* rho0 */
    mulsd %xmm1, %xmm0      /* c1*rho0 */
    mulsd %xmm7, %xmm0      /* c1*rho0*vz0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd %xmm9, %xmm2      /* rho */
    mulsd %xmm2, %xmm1      /* c2*rho */
    mulsd %xmm12, %xmm1     /* c2*rho*vz */
    addsd %xmm1, %xmm0
    
    movsd 24(%rcx,%r12), %xmm1      /* flux[i][3] */
    movsd 64(%rcx,%r12), %xmm2      /* flux[i+1][3] */
    subsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -96(%rbp)          /* W[3] */
    
    /* W[4] = c1*rho0*E0 + c2*rho*E - (dt/dx)*(flux[i+1][4] - flux[i][4]) */
    movsd -24(%rbp), %xmm0  /* c1 */
    movsd %xmm4, %xmm1      /* rho0 */
    mulsd %xmm1, %xmm0      /* c1*rho0 */
    mulsd %xmm8, %xmm0      /* c1*rho0*E0 */
    movsd -32(%rbp), %xmm1  /* c2 */
    movsd %xmm9, %xmm2      /* rho */
    mulsd %xmm2, %xmm1      /* c2*rho */
    mulsd %xmm13, %xmm1     /* c2*rho*E */
    addsd %xmm1, %xmm0
    
    movsd 32(%rcx,%r12), %xmm1      /* flux[i][4] */
    movsd 72(%rcx,%r12), %xmm2      /* flux[i+1][4] */
    subsd %xmm1, %xmm2
    mulsd -64(%rbp), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, -104(%rbp)         /* W[4] */
    
    /* rho' = max(W[0], smalldens) */
    movsd -72(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)         /* rho' */
    
    /* vx' = W[1] / rho' */
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)         /* vx' */
    
    /* vy' = W[2] / rho' */
    movsd -88(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -128(%rbp)         /* vy' */
    
    /* vz' = W[3] / rho' */
    movsd -96(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -136(%rbp)         /* vz' */
    
    /* E' = max(W[4] / rho', smalle) */
    movsd -104(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd -56(%rbp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -144(%rbp)         /* E' */
    
    /* e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) */
    movsd -120(%rbp), %xmm0
    mulsd %xmm0, %xmm0              /* vx'^2 */
    movsd -128(%rbp), %xmm1
    mulsd %xmm1, %xmm1              /* vy'^2 */
    addsd %xmm1, %xmm0
    movsd -136(%rbp), %xmm1
    mulsd %xmm1, %xmm1              /* vz'^2 */
    addsd %xmm1, %xmm0              /* sum of squares */
    
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm0              /* 0.5 * sum */
    movsd -144(%rbp), %xmm1
    subsd %xmm0, %xmm1              /* E' - 0.5*(...) */
    movsd -56(%rbp), %xmm0
    maxsd %xmm0, %xmm1
    movsd %xmm1, -152(%rbp)         /* e' */
    
    /* Store results to s[i] */
    mov %r11, %rax
    imul $48, %rax
    movsd -112(%rbp), %xmm0
    movsd %xmm0, (%rdx,%rax)        /* rho' */
    movsd -120(%rbp), %xmm0
    movsd %xmm0, 8(%rdx,%rax)       /* vx' */
    movsd -128(%rbp), %xmm0
    movsd %xmm0, 16(%rdx,%rax)      /* vy' */
    movsd -136(%rbp), %xmm0
    movsd %xmm0, 24(%rdx,%rax)      /* vz' */
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 32(%rdx,%rax)      /* E' */
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 40(%rdx,%rax)      /* e' */
    
    inc %r11
    jmp .cell_loop
    
.done:
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
