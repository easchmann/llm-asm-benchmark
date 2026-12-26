/* x86-64 assembly implementation of spark_rkupdate */
.globl spark_rkupdate
.align 16
spark_rkupdate:
    /* Arguments (System V x86-64 calling convention):
       rdi = n
       rsi = s0
       rdx = s
       rcx = flux
       xmm0 = dt
       xmm1 = dx
       xmm2 = c1
       xmm3 = c2
       [rsp+8] = c3
       [rsp+16] = smalldens
       [rsp+24] = smalle
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Load parameters from stack */
    movsd 16(%rbp), %xmm4      /* c3 */
    movsd 24(%rbp), %xmm5      /* smalldens */
    movsd 32(%rbp), %xmm6      /* smalle */
    
    /* Precompute theta = c3 * dt */
    mulsd %xmm0, %xmm4          /* theta = c3 * dt in xmm4 */
    
    /* Precompute 1/dx */
    movsd $1.0, %xmm7
    divsd %xmm1, %xmm7          /* 1/dx in xmm7 */
    
    /* Save constants on stack for loop */
    movsd %xmm2, -8(%rbp)       /* c1 */
    movsd %xmm3, -16(%rbp)      /* c2 */
    movsd %xmm4, -24(%rbp)      /* theta */
    movsd %xmm5, -32(%rbp)      /* smalldens */
    movsd %xmm6, -40(%rbp)      /* smalle */
    movsd %xmm7, -48(%rbp)      /* 1/dx */
    
    xor %r12, %r12              /* i = 0 */
    
.loop_cells:
    cmp %rdi, %r12
    jge .loop_end
    
    /* i = r12, compute addresses */
    mov %r12, %rax
    imul $6, %rax               /* 6*i */
    
    /* Load U^0 from s0 */
    movsd (%rsi,%rax,8), %xmm0  /* rho0 = s0[6*i] */
    movsd 8(%rsi,%rax,8), %xmm1 /* vx0 = s0[6*i+1] */
    movsd 16(%rsi,%rax,8), %xmm2 /* vy0 = s0[6*i+2] */
    movsd 24(%rsi,%rax,8), %xmm3 /* vz0 = s0[6*i+3] */
    movsd 32(%rsi,%rax,8), %xmm4 /* q0 = s0[6*i+4] */
    
    /* Form conservative U^0 */
    movsd %xmm0, -56(%rbp)      /* rho0 */
    movsd %xmm1, -64(%rbp)      /* vx0 */
    movsd %xmm2, -72(%rbp)      /* vy0 */
    movsd %xmm3, -80(%rbp)      /* vz0 */
    movsd %xmm4, -88(%rbp)      /* q0 */
    
    /* m0x = rho0 * vx0 */
    mulsd %xmm0, %xmm1
    /* m0y = rho0 * vy0 */
    mulsd %xmm0, %xmm2
    /* m0z = rho0 * vz0 */
    mulsd %xmm0, %xmm3
    /* E0 = rho0 * q0 */
    mulsd %xmm0, %xmm4
    
    movsd %xmm1, -96(%rbp)      /* m0x */
    movsd %xmm2, -104(%rbp)     /* m0y */
    movsd %xmm3, -112(%rbp)     /* m0z */
    movsd %xmm4, -120(%rbp)     /* E0 */
    
    /* Load U^s from s */
    mov %r12, %rax
    imul $6, %rax
    movsd (%rdx,%rax,8), %xmm0  /* rhos = s[6*i] */
    movsd 8(%rdx,%rax,8), %xmm1 /* vxs = s[6*i+1] */
    movsd 16(%rdx,%rax,8), %xmm2 /* vys = s[6*i+2] */
    movsd 24(%rdx,%rax,8), %xmm3 /* vzs = s[6*i+3] */
    movsd 32(%rdx,%rax,8), %xmm4 /* qs = s[6*i+4] */
    
    /* Form conservative U^s */
    movsd %xmm0, -128(%rbp)     /* rhos - using new stack space */
    push %rax
    sub $8, %rsp
    movsd %xmm1, (%rsp)         /* vxs */
    
    /* Compute m^s values */
    mulsd %xmm0, %xmm1          /* msx = rhos * vxs */
    mulsd %xmm0, %xmm2          /* msy = rhos * vys */
    mulsd %xmm0, %xmm3          /* msz = rhos * vzs */
    mulsd %xmm0, %xmm4          /* Es = rhos * qs */
    
    /* Get c1, c2, theta, smalldens, smalle, 1/dx from stack */
    movsd -8(%rbp), %xmm5       /* c1 */
    movsd -16(%rbp), %xmm6      /* c2 */
    movsd -24(%rbp), %xmm7      /* theta */
    
    /* Compute flux differences (DF) */
    /* Get flux[5*i] and flux[5*(i+1)] */
    mov %r12, %rax
    imul $5, %rax
    
    /* F^- = flux at face i */
    movsd (%rcx,%rax,8), %xmm8      /* mass flux at face i */
    movsd 8(%rcx,%rax,8), %xmm9     /* x-momentum flux at face i */
    movsd 16(%rcx,%rax,8), %xmm10   /* y-momentum flux at face i */
    movsd 24(%rcx,%rax,8), %xmm11   /* z-momentum flux at face i */
    movsd 32(%rcx,%rax,8), %xmm12   /* energy flux at face i */
    
    /* F^+ = flux at face i+1 */
    lea 40(%rcx,%rax,8), %rax
    movsd (%rax), %xmm13            /* mass flux at face i+1 */
    movsd 8(%rax), %xmm14           /* x-momentum flux at face i+1 */
    movsd 16(%rax), %xmm15          /* y-momentum flux at face i+1 */
    
    /* Store and reload for more registers */
    push %rcx
    push %rdx
    push %rsi
    push %rdi
    push %r12
    
    movsd 24(%rax), %xmm0           /* z-momentum flux at face i+1 */
    movsd 32(%rax), %xmm1           /* energy flux at face i+1 */
    
    /* DF = (F^+ - F^-) / dx */
    subsd %xmm8, %xmm13             /* mass DF */
    subsd %xmm9, %xmm14             /* x-momentum DF */
    subsd %xmm10, %xmm15            /* y-momentum DF */
    subsd %xmm11, %xmm0             /* z-momentum DF */
    subsd %xmm12, %xmm1             /* energy DF */
    
    movsd -48(%rbp), %xmm2          /* 1/dx */
    mulsd %xmm2, %xmm13
    mulsd %xmm2, %xmm14
    mulsd %xmm2, %xmm15
    mulsd %xmm2, %xmm0
    mulsd %xmm2, %xmm1
    
    /* Now compute U = a*U^0 + b*U^s - theta*DF */
    /* Load a, b from earlier */
    movsd -8(%rbp), %xmm2       /* c1 */
    movsd -16(%rbp), %xmm3      /* c2 */
    movsd -24(%rbp), %xmm4      /* theta */
    
    /* Load U^0 components */
    movsd -56(%rbp), %xmm5      /* rho0 */
    movsd -96(%rbp), %xmm6      /* m0x */
    movsd -104(%rbp), %xmm7     /* m0y */
    movsd -112(%rbp), %xmm8     /* m0z */
    movsd -120(%rbp), %xmm9     /* E0 */
    
    /* Compute a*U^0 */
    mulsd %xmm2, %xmm5          /* a*rho0 */
    mulsd %xmm2, %xmm6          /* a*m0x */
    mulsd %xmm2, %xmm7          /* a*m0y */
    mulsd %xmm2, %xmm8          /* a*m0z */
    mulsd %xmm2, %xmm9          /* a*E0 */
    
    /* Add b*U^s */
    movsd -128(%rbp), %xmm10     /* rhos */
    mulsd %xmm3, %xmm10         /* b*rhos */
    addsd %xmm10, %xmm5         /* rho~ */
    
    /* For m^s components, need to recompute from s */
    pop %r12
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx
    
    mov %r12, %rax
    imul $6, %rax
    movsd (%rdx,%rax,8), %xmm10  /* rhos */
    movsd 8(%rdx,%rax,8), %xmm11 /* vxs */
    movsd 16(%rdx,%rax,8), %xmm12 /* vys */
    movsd 24(%rdx,%rax,8), %xmm13 /* vzs */
    movsd 32(%rdx,%rax,8), %xmm14 /* qs */
    
    movsd -16(%rbp), %xmm3       /* c2 */
    movsd -8(%rbp), %xmm2        /* c1 - for theta */
    
    /* m^s values */
    mulsd %xmm10, %xmm11         /* rhos*vxs */
    mulsd %xmm10, %xmm12         /* rhos*vys */
    mulsd %xmm10, %xmm13         /* rhos*vzs */
    mulsd %xmm10, %xmm14         /* rhos*qs */
    
    /* b * m^s */
    mulsd %xmm3, %xmm11
    mulsd %xmm3, %xmm12
    mulsd %xmm3, %xmm13
    mulsd %xmm3, %xmm14
    
    /* Add to a*U^0 components */
    addsd %xmm11, %xmm6          /* m~x */
    addsd %xmm12, %xmm7          /* m~y */
    addsd %xmm13, %xmm8          /* m~z */
    addsd %xmm14, %xmm9          /* E~ */
    
    /* Reload DF values and apply theta correction */
    mov %r12, %rax
    imul $5, %rax
    
    movsd (%rcx,%rax,8), %xmm10     /* mass flux at face i */
    movsd 8(%rcx,%rax,8), %xmm11    /* x-momentum flux at face i */
    movsd 16(%rcx,%rax,8), %xmm12   /* y-momentum flux at face i */
    movsd 24(%rcx,%rax,8), %xmm13   /* z-momentum flux at face i */
    movsd 32(%rcx,%rax,8), %xmm14   /* energy flux at face i */
    
    lea 40(%rcx,%rax,8), %rax
    movsd (%rax), %xmm0             /* mass flux at face i+1 */
    movsd 8(%rax), %xmm1            /* x-momentum flux at face i+1 */
    movsd 16(%rax), %xmm2           /* y-momentum flux at face i+1 */
    movsd 24(%rax), %xmm3           /* z-momentum flux at face i+1 */
    movsd 32(%rax), %xmm4           /* energy flux at face i+1 */
    
    /* Compute DF components */
    subsd %xmm10, %xmm0             /* (F+_mass - F-_mass) */
    subsd %xmm11, %xmm1             /* (F+_mx - F-_mx) */
    subsd %xmm12, %xmm2             /* (F+_my - F-_my) */
    subsd %xmm13, %xmm3             /* (F+_mz - F-_mz) */
    subsd %xmm14, %xmm4             /* (F+_E - F-_E) */
    
    movsd -48(%rbp), %xmm10         /* 1/dx */
    mulsd %xmm10, %xmm0
    mulsd %xmm10, %xmm1
    mulsd %xmm10, %xmm2
    mulsd %xmm10, %xmm3
    mulsd %xmm10, %xmm4
    
    /* Apply theta*DF correction */
    movsd -24(%rbp), %xmm10         /* theta */
    mulsd %xmm10, %xmm0             /* theta*DF_mass */
    mulsd %xmm10, %xmm1             /* theta*DF_mx */
    mulsd %xmm10, %xmm2             /* theta*DF_my */
    mulsd %xmm10, %xmm3             /* theta*DF_mz */
    mulsd %xmm10, %xmm4             /* theta*DF_E */
    
    /* U = a*U^0 + b*U^s - theta*DF */
    subsd %xmm0, %xmm5             /* rho~ */
    subsd %xmm1, %xmm6             /* m~x */
    subsd %xmm2, %xmm7             /* m~y */
    subsd %xmm3, %xmm8             /* m~z */
    subsd %xmm4, %xmm9             /* E~ */
    
    /* Now apply the update formulas */
    movsd -32(%rbp), %xmm10         /* smalldens */
    movsd -40(%rbp), %xmm11         /* smalle */
    
    /* rho+ = max(rho~, smalldens) */
    maxsd %xmm10, %xmm5
    
    /* u+ = m~ / rho+ */
    movsd %xmm5, %xmm0             /* rho+ */
    movsd $1.0, %xmm12
    divsd %xmm0, %xmm12             /* 1/rho+ */
    
    movsd %xmm6, %xmm1             /* m~x */
    movsd %xmm7, %xmm2             /* m~y */
    movsd %xmm8, %xmm3             /* m~z */
    
    mulsd %xmm12, %xmm1             /* u+x */
    mulsd %xmm12, %xmm2             /* u+y */
    mulsd %xmm12, %xmm3             /* u+z */
    
    /* q+ = max(smalle, E~/rho+) */
    movsd %xmm9, %xmm13            /* E~ */
    mulsd %xmm12, %xmm13            /* E~/rho+ */
    maxsd %xmm11, %xmm13            /* q+ */
    
    /* k+ = (1/2)|u+|^2 */
    movsd %xmm1, %xmm14             /* u+x */
    mulsd %xmm14, %xmm14            /* (u+x)^2 */
    movsd %xmm2, %xmm15             /* u+y */
    mulsd %xmm15, %xmm15            /* (u+y)^2 */
    addsd %xmm15, %xmm14            /* (u+x)^2 + (u+y)^2 */
    movsd %xmm3, %xmm15             /* u+z */
    mulsd %xmm15, %xmm15            /* (u+z)^2 */
    addsd %xmm15, %xmm14            /* |u+|^2 */
    movsd $0.5, %xmm15
    mulsd %xmm15, %xmm14            /* k+ = (1/2)|u+|^2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm13, %xmm15            /* q+ */
    subsd %xmm14, %xmm15            /* q+ - k+ */
    maxsd %xmm11, %xmm15            /* e+ */
    
    /* Store results in s[6*i + ...] */
    mov %r12, %rax
    imul $6, %rax
    
    movsd %xmm0, (%rdx,%rax,8)      /* rho+ */
    movsd %xmm1, 8(%rdx,%rax,8)     /* u+x */
    movsd %xmm2, 16(%rdx,%rax,8)    /* u+y */
    movsd %xmm3, 24(%rdx,%rax,8)    /* u+z */
    movsd %xmm13, 32(%rdx,%rax,8)   /* q+ */
    movsd %xmm15, 40(%rdx,%rax,8)   /* e+ */
    
    /* Next cell */
    inc %r12
    jmp .loop_cells
    
.loop_end:
    /* Restore registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
