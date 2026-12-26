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
       xmm4 = c3
       xmm5 = smalldens
       xmm6 = smalle
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    /* Save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    
    /* Save FP arguments on stack for later use */
    movsd %xmm0, -8(%rbp)       /* dt */
    movsd %xmm1, -16(%rbp)      /* dx */
    movsd %xmm2, -24(%rbp)      /* c1 */
    movsd %xmm3, -32(%rbp)      /* c2 */
    movsd %xmm4, -40(%rbp)      /* c3 */
    movsd %xmm5, -48(%rbp)      /* smalldens */
    movsd %xmm6, -56(%rbp)      /* smalle */
    
    /* Precompute theta = c3 * dt */
    mulsd %xmm0, %xmm4          /* theta in xmm4 */
    movsd %xmm4, -64(%rbp)      /* save theta */
    
    /* Precompute 1/dx */
    movq $0x3ff0000000000000, %rax  /* 1.0 as double */
    movq %rax, -72(%rbp)
    movsd -72(%rbp), %xmm7
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm7          /* 1/dx in xmm7 */
    movsd %xmm7, -80(%rbp)      /* save 1/dx */
    
    xor %r12, %r12              /* i = 0 */
    
.loop_cells:
    cmp %rdi, %r12
    jge .loop_end
    
    /* i = r12, compute base index */
    mov %r12, %rax
    imul $6, %rax               /* 6*i for state arrays */
    
    /* Load U^0 from s0 */
    movsd (%rsi,%rax,8), %xmm0  /* rho0 = s0[6*i] */
    movsd 8(%rsi,%rax,8), %xmm1 /* vx0 = s0[6*i+1] */
    movsd 16(%rsi,%rax,8), %xmm2 /* vy0 = s0[6*i+2] */
    movsd 24(%rsi,%rax,8), %xmm3 /* vz0 = s0[6*i+3] */
    movsd 32(%rsi,%rax,8), %xmm4 /* q0 = s0[6*i+4] */
    
    /* Form conservative U^0: m = rho * v, E = rho * q */
    movapd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* m0x = rho0 * vx0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* m0y = rho0 * vy0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* m0z = rho0 * vz0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* E0 = rho0 * q0 */
    
    /* Save U^0 */
    movsd %xmm0, -88(%rbp)      /* rho0 */
    movsd %xmm1, -96(%rbp)      /* m0x */
    movsd %xmm2, -104(%rbp)     /* m0y */
    movsd %xmm3, -112(%rbp)     /* m0z */
    movsd %xmm4, -120(%rbp)     /* E0 */
    
    /* Load U^s from s */
    movsd (%rdx,%rax,8), %xmm0  /* rhos = s[6*i] */
    movsd 8(%rdx,%rax,8), %xmm1 /* vxs = s[6*i+1] */
    movsd 16(%rdx,%rax,8), %xmm2 /* vys = s[6*i+2] */
    movsd 24(%rdx,%rax,8), %xmm3 /* vzs = s[6*i+3] */
    movsd 32(%rdx,%rax,8), %xmm4 /* qs = s[6*i+4] */
    
    /* Form conservative U^s */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* msx = rhos * vxs */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* msy = rhos * vys */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* msz = rhos * vzs */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* Es = rhos * qs */
    
    /* Load flux indices */
    mov %r12, %r13
    imul $5, %r13               /* 5*i for flux array */
    
    /* Load F^- (face i) */
    movsd (%rcx,%r13,8), %xmm5      /* F-[0] mass */
    movsd 8(%rcx,%r13,8), %xmm6     /* F-[1] x-momentum */
    movsd 16(%rcx,%r13,8), %xmm7    /* F-[2] y-momentum */
    movsd 24(%rcx,%r13,8), %xmm8    /* F-[3] z-momentum */
    movsd 32(%rcx,%r13,8), %xmm9    /* F-[4] energy */
    
    /* Load F^+ (face i+1) = flux[5*(i+1)] */
    movsd 40(%rcx,%r13,8), %xmm10   /* F+[0] mass */
    movsd 48(%rcx,%r13,8), %xmm11   /* F+[1] x-momentum */
    movsd 56(%rcx,%r13,8), %xmm12   /* F+[2] y-momentum */
    movsd 64(%rcx,%r13,8), %xmm13   /* F+[3] z-momentum */
    movsd 72(%rcx,%r13,8), %xmm14   /* F+[4] energy */
    
    /* Compute DF = (F^+ - F^-) / dx */
    subsd %xmm5, %xmm10             /* DF mass */
    subsd %xmm6, %xmm11             /* DF x-mom */
    subsd %xmm7, %xmm12             /* DF y-mom */
    subsd %xmm8, %xmm13             /* DF z-mom */
    subsd %xmm9, %xmm14             /* DF energy */
    
    movsd -80(%rbp), %xmm5          /* 1/dx */
    mulsd %xmm5, %xmm10
    mulsd %xmm5, %xmm11
    mulsd %xmm5, %xmm12
    mulsd %xmm5, %xmm13
    mulsd %xmm5, %xmm14
    
    /* Save DF values */
    movsd %xmm10, -128(%rbp)        /* DF_mass */
    movsd %xmm11, %xmm10            /* DF_mx -> xmm10 for later */
    movsd %xmm12, %xmm11            /* DF_my -> xmm11 for later */
    movsd %xmm13, %xmm12            /* DF_mz -> xmm12 for later */
    movsd %xmm14, %xmm13            /* DF_E -> xmm13 for later */
    
    /* Now compute U = a*U^0 + b*U^s - theta*DF */
    movsd -24(%rbp), %xmm5          /* c1 (a) */
    movsd -32(%rbp), %xmm6          /* c2 (b) */
    movsd -64(%rbp), %xmm7          /* theta */
    
    /* Load U^0 */
    movsd -88(%rbp), %xmm0          /* rho0 */
    movsd -96(%rbp), %xmm1          /* m0x */
    movsd -104(%rbp), %xmm2         /* m0y */
    movsd -112(%rbp), %xmm3         /* m0z */
    movsd -120(%rbp), %xmm4         /* E0 */
    
    /* rho~ = a*rho0 + b*rhos - theta*DF_mass */
    movsd %xmm0, %xmm14
    mulsd %xmm5, %xmm14             /* a*rho0 */
    movsd 0(%rdx,%rax,8), %xmm8     /* rhos (reload) */
    movsd %xmm8, %xmm9
    mulsd %xmm6, %xmm9              /* b*rhos */
    addsd %xmm9, %xmm14             /* a*rho0 + b*rhos */
    movsd -128(%rbp), %xmm9         /* DF_mass */
    mulsd %xmm7, %xmm9              /* theta*DF_mass */
    subsd %xmm9, %xmm14             /* rho~ */
    
    /* m~x = a*m0x + b*msx - theta*DF_mx */
    movsd %xmm1, %xmm9
    mulsd %xmm5, %xmm9              /* a*m0x */
    movsd 8(%rdx,%rax,8), %xmm15    /* vxs * rhos (need to recalc) */
    movsd 0(%rdx,%rax,8), %xmm8     /* rhos */
    movsd 8(%rdx,%rax,8), %xmm15    /* vxs */
    mulsd %xmm8, %xmm15             /* msx */
    mulsd %xmm6, %xmm15             /* b*msx */
    addsd %xmm15, %xmm9             /* a*m0x + b*msx */
    mulsd %xmm7, %xmm10             /* theta*DF_mx */
    subsd %xmm10, %xmm9             /* m~x */
    
    /* m~y = a*m0y + b*msy - theta*DF_my */
    movsd %xmm2, %xmm10
    mulsd %xmm5, %xmm10             /* a*m0y */
    movsd 16(%rdx,%rax,8), %xmm15   /* vys */
    mulsd %xmm8, %xmm15             /* msy (rhos already in xmm8) */
    mulsd %xmm6, %xmm15             /* b*msy */
    addsd %xmm15, %xmm10            /* a*m0y + b*msy */
    mulsd %xmm7, %xmm11             /* theta*DF_my */
    subsd %xmm11, %xmm10            /* m~y */
    
    /* m~z = a*m0z + b*msz - theta*DF_mz */
    movsd %xmm3, %xmm11
    mulsd %xmm5, %xmm11             /* a*m0z */
    movsd 24(%rdx,%rax,8), %xmm15   /* vzs */
    mulsd %xmm8, %xmm15             /* msz */
    mulsd %xmm6, %xmm15             /* b*msz */
    addsd %xmm15, %xmm11            /* a*m0z + b*msz */
    mulsd %xmm7, %xmm12             /* theta*DF_mz */
    subsd %xmm12, %xmm11            /* m~z */
    
    /* E~ = a*E0 + b*Es - theta*DF_E */
    movsd %xmm4, %xmm12
    mulsd %xmm5, %xmm12             /* a*E0 */
    movsd 32(%rdx,%rax,8), %xmm15   /* qs */
    mulsd %xmm8, %xmm15             /* Es (rhos in xmm8) */
    mulsd %xmm6, %xmm15             /* b*Es */
    addsd %xmm15, %xmm12            /* a*E0 + b*Es */
    mulsd %xmm7, %xmm13             /* theta*DF_E */
    subsd %xmm13, %xmm12            /* E~ */
    
    /* Now: xmm14=rho~, xmm9=m~x, xmm10=m~y, xmm11=m~z, xmm12=E~ */
    
    /* rho+ = max(rho~, smalldens) */
    movsd -48(%rbp), %xmm0          /* smalldens */
    movsd %xmm14, %xmm1
    maxsd %xmm0, %xmm1              /* rho+ */
    
    /* Compute 1/rho+ */
    movq $0x3ff0000000000000, %rax  /* 1.0 */
    movq %rax, -72(%rbp)
    movsd -72(%rbp), %xmm2
    divsd %xmm1, %xmm2              /* 1/rho+ */
    
    /* u+ = m~ / rho+ */
    movsd %xmm9, %xmm3
    mulsd %xmm2, %xmm3              /* u+x */
    
    movsd %xmm10, %xmm4
    mulsd %xmm2, %xmm4              /* u+y */
    
    movsd %xmm11, %xmm5
    mulsd %xmm2, %xmm5              /* u+z */
    
    /* q+ = max(smalle, E~/rho+) */
    movsd %xmm12, %xmm6
    mulsd %xmm2, %xmm6              /* E~/rho+ */
    movsd -56(%rbp), %xmm7          /* smalle */
    maxsd %xmm7, %xmm6              /* q+ */
    
    /* k+ = (1/2)|u+|^2 */
    movsd %xmm3, %xmm8              /* u+x */
    mulsd %xmm8, %xmm8              /* (u+x)^2 */
    movsd %xmm4, %xmm13             /* u+y */
    mulsd %xmm13, %xmm13            /* (u+y)^2 */
    addsd %xmm13, %xmm8             /* (u+x)^2 + (u+y)^2 */
    movsd %xmm5, %xmm13             /* u+z */
    mulsd %xmm13, %xmm13            /* (u+z)^2 */
    addsd %xmm13, %xmm8             /* |u+|^2 */
    
    movq $0x3fe0000000000000, %rax  /* 0.5 */
    movq %rax, -72(%rbp)
    movsd -72(%rbp), %xmm13
    mulsd %xmm13, %xmm8             /* k+ = (1/2)|u+|^2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm6, %xmm13             /* q+ */
    subsd %xmm8, %xmm13             /* q+ - k+ */
    maxsd %xmm7, %xmm13             /* e+ */
    
    /* Store results: s[6*i] = rho+, s[6*i+1] = u+x, s[6*i+2] = u+y, s[6*i+3] = u+z, s[6*i+4] = q+, s[6*i+5] = e+ */
    movsd %xmm1, (%rdx,%rax,8)      /* rho+ */
    movsd %xmm3, 8(%rdx,%rax,8)     /* u+x */
    movsd %xmm4, 16(%rdx,%rax,8)    /* u+y */
    movsd %xmm5, 24(%rdx,%rax,8)    /* u+z */
    movsd %xmm6, 32(%rdx,%rax,8)    /* q+ */
    movsd %xmm13, 40(%rdx,%rax,8)   /* e+ */
    
    /* Next cell */
    inc %r12
    jmp .loop_cells
    
.loop_end:
    /* Restore registers */
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
