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
    sub $256, %rsp
    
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
    
    /* Precompute 1/dx using xorps to zero xmm7, then set to 1.0 via integer manipulation */
    /* Actually, use divsd with 1.0: move 1.0 via bit pattern */
    movq $0x3ff0000000000000, %rax  /* 1.0 as double */
    movq %rax, -200(%rbp)
    movsd -200(%rbp), %xmm7
    divsd %xmm1, %xmm7          /* 1/dx in xmm7 */
    
    /* Save constants on stack for loop */
    movsd %xmm2, -208(%rbp)      /* c1 */
    movsd %xmm3, -216(%rbp)      /* c2 */
    movsd %xmm4, -224(%rbp)      /* theta */
    movsd %xmm5, -232(%rbp)      /* smalldens */
    movsd %xmm6, -240(%rbp)      /* smalle */
    movsd %xmm7, -248(%rbp)      /* 1/dx */
    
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
    
    /* Save rho0 for later use */
    movsd %xmm0, -120(%rbp)
    
    /* Form conservative U^0: m = rho * v, E = rho * q */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* m0x = rho0 * vx0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* m0y = rho0 * vy0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* m0z = rho0 * vz0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* E0 = rho0 * q0 */
    
    movsd %xmm1, -128(%rbp)      /* m0x */
    movsd %xmm2, -136(%rbp)      /* m0y */
    movsd %xmm3, -144(%rbp)      /* m0z */
    movsd %xmm4, -152(%rbp)      /* E0 */
    
    /* Load U^s from s */
    mov %r12, %rax
    imul $6, %rax
    movsd (%rdx,%rax,8), %xmm0  /* rhos = s[6*i] */
    movsd 8(%rdx,%rax,8), %xmm1 /* vxs = s[6*i+1] */
    movsd 16(%rdx,%rax,8), %xmm2 /* vys = s[6*i+2] */
    movsd 24(%rdx,%rax,8), %xmm3 /* vzs = s[6*i+3] */
    movsd 32(%rdx,%rax,8), %xmm4 /* qs = s[6*i+4] */
    
    movsd %xmm0, -160(%rbp)     /* rhos */
    
    /* Form conservative U^s */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* msx = rhos * vxs */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* msy = rhos * vys */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* msz = rhos * vzs */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* Es = rhos * qs */
    
    movsd %xmm1, -168(%rbp)      /* msx */
    movsd %xmm2, -176(%rbp)      /* msy */
    movsd %xmm3, -184(%rbp)      /* msz */
    movsd %xmm4, -192(%rbp)      /* Es */
    
    /* Compute flux differences (DF) */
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
    movsd (%rax), %xmm0             /* mass flux at face i+1 */
    movsd 8(%rax), %xmm1            /* x-momentum flux at face i+1 */
    movsd 16(%rax), %xmm2           /* y-momentum flux at face i+1 */
    movsd 24(%rax), %xmm3           /* z-momentum flux at face i+1 */
    movsd 32(%rax), %xmm4           /* energy flux at face i+1 */
    
    /* DF = (F^+ - F^-) / dx */
    subsd %xmm8, %xmm0             /* mass DF */
    subsd %xmm9, %xmm1             /* x-momentum DF */
    subsd %xmm10, %xmm2            /* y-momentum DF */
    subsd %xmm11, %xmm3            /* z-momentum DF */
    subsd %xmm12, %xmm4            /* energy DF */
    
    movsd -248(%rbp), %xmm5         /* 1/dx */
    mulsd %xmm5, %xmm0
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm2
    mulsd %xmm5, %xmm3
    mulsd %xmm5, %xmm4
    
    movsd %xmm0, -64(%rbp)          /* DF_mass */
    movsd %xmm1, -72(%rbp)          /* DF_mx */
    movsd %xmm2, -80(%rbp)          /* DF_my */
    movsd %xmm3, -88(%rbp)          /* DF_mz */
    movsd %xmm4, -96(%rbp)          /* DF_E */
    
    /* Now compute U = a*U^0 + b*U^s - theta*DF */
    movsd -208(%rbp), %xmm0         /* c1 (a) */
    movsd -216(%rbp), %xmm1         /* c2 (b) */
    movsd -224(%rbp), %xmm2         /* theta */
    
    /* Load U^0 */
    movsd -120(%rbp), %xmm3         /* rho0 */
    movsd -128(%rbp), %xmm4         /* m0x */
    movsd -136(%rbp), %xmm5         /* m0y */
    movsd -144(%rbp), %xmm6         /* m0z */
    movsd -152(%rbp), %xmm7         /* E0 */
    
    /* a*U^0 */
    mulsd %xmm0, %xmm3              /* a*rho0 */
    movsd %xmm4, %xmm8
    mulsd %xmm0, %xmm8              /* a*m0x */
    movsd %xmm5, %xmm9
    mulsd %xmm0, %xmm9              /* a*m0y */
    movsd %xmm6, %xmm10
    mulsd %xmm0, %xmm10             /* a*m0z */
    movsd %xmm7, %xmm11
    mulsd %xmm0, %xmm11             /* a*E0 */
    
    /* Add b*U^s */
    movsd -160(%rbp), %xmm12        /* rhos */
    movsd %xmm12, %xmm13
    mulsd %xmm1, %xmm13             /* b*rhos */
    addsd %xmm13, %xmm3             /* rho~ */
    
    movsd -168(%rbp), %xmm13        /* msx */
    movsd %xmm13, %xmm14
    mulsd %xmm1, %xmm14             /* b*msx */
    addsd %xmm14, %xmm8             /* m~x */
    
    movsd -176(%rbp), %xmm14        /* msy */
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15             /* b*msy */
    addsd %xmm15, %xmm9             /* m~y */
    
    movsd -184(%rbp), %xmm14        /* msz */
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15             /* b*msz */
    addsd %xmm15, %xmm10            /* m~z */
    
    movsd -192(%rbp), %xmm14        /* Es */
    movsd %xmm14, %xmm15
    mulsd %xmm1, %xmm15             /* b*Es */
    addsd %xmm15, %xmm11            /* E~ */
    
    /* Subtract theta*DF */
    movsd -64(%rbp), %xmm13         /* DF_mass */
    movsd %xmm13, %xmm14
    mulsd %xmm2, %xmm14             /* theta*DF_mass */
    subsd %xmm14, %xmm3             /* rho~ */
    
    movsd -72(%rbp), %xmm14         /* DF_mx */
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15             /* theta*DF_mx */
    subsd %xmm15, %xmm8             /* m~x */
    
    movsd -80(%rbp), %xmm14         /* DF_my */
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15             /* theta*DF_my */
    subsd %xmm15, %xmm9             /* m~y */
    
    movsd -88(%rbp), %xmm14         /* DF_mz */
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15             /* theta*DF_mz */
    subsd %xmm15, %xmm10            /* m~z */
    
    movsd -96(%rbp), %xmm14         /* DF_E */
    movsd %xmm14, %xmm15
    mulsd %xmm2, %xmm15             /* theta*DF_E */
    subsd %xmm15, %xmm11            /* E~ */
    
    /* Save U values */
    movsd %xmm3, -64(%rbp)          /* rho~ */
    movsd %xmm8, -72(%rbp)          /* m~x */
    movsd %xmm9, -80(%rbp)          /* m~y */
    movsd %xmm10, -88(%rbp)         /* m~z */
    movsd %xmm11, -96(%rbp)         /* E~ */
    
    /* Now apply the update formulas */
    movsd -232(%rbp), %xmm0         /* smalldens */
    movsd -240(%rbp), %xmm1         /* smalle */
    
    movsd -64(%rbp), %xmm2          /* rho~ */
    maxsd %xmm0, %xmm2              /* rho+ = max(rho~, smalldens) */
    
    /* Compute 1/rho+ */
    movq $0x3ff0000000000000, %rax  /* 1.0 as double */
    movq %rax, -200(%rbp)
    movsd -200(%rbp), %xmm3
    divsd %xmm2, %xmm3              /* 1/rho+ */
    
    /* u+ = m~ / rho+ */
    movsd -72(%rbp), %xmm4          /* m~x */
    movsd %xmm4, %xmm5
    mulsd %xmm3, %xmm5              /* u+x */
    
    movsd -80(%rbp), %xmm4          /* m~y */
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6              /* u+y */
    
    movsd -88(%rbp), %xmm4          /* m~z */
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7              /* u+z */
    
    /* q+ = max(smalle, E~/rho+) */
    movsd -96(%rbp), %xmm4          /* E~ */
    movsd %xmm4, %xmm8
    mulsd %xmm3, %xmm8              /* E~/rho+ */
    maxsd %xmm1, %xmm8              /* q+ */
    
    /* k+ = (1/2)|u+|^2 */
    movsd %xmm5, %xmm9              /* u+x */
    mulsd %xmm9, %xmm9              /* (u+x)^2 */
    movsd %xmm6, %xmm10             /* u+y */
    mulsd %xmm10, %xmm10            /* (u+y)^2 */
    addsd %xmm10, %xmm9             /* (u+x)^2 + (u+y)^2 */
    movsd %xmm7, %xmm10             /* u+z */
    mulsd %xmm10, %xmm10            /* (u+z)^2 */
    addsd %xmm10, %xmm9             /* |u+|^2 */
    
    movq $0x3fe0000000000000, %rax  /* 0.5 as double */
    movq %rax, -200(%rbp)
    movsd -200(%rbp), %xmm10
    mulsd %xmm10, %xmm9             /* k+ = (1/2)|u+|^2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm8, %xmm10             /* q+ */
    subsd %xmm9, %xmm10             /* q+ - k+ */
    maxsd %xmm1, %xmm10             /* e+ */
    
    /* Store results in s[6*i + ...] */
    mov %r12, %rax
    imul $6, %rax
    
    movsd %xmm2, (%rdx,%rax,8)      /* rho+ */
    movsd %xmm5, 8(%rdx,%rax,8)     /* u+x */
    movsd %xmm6, 16(%rdx,%rax,8)    /* u+y */
    movsd %xmm7, 24(%rdx,%rax,8)    /* u+z */
    movsd %xmm8, 32(%rdx,%rax,8)    /* q+ */
    movsd %xmm10, 40(%rdx,%rax,8)   /* e+ */
    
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
