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
    sub $192, %rsp           /* Allocate stack space */
    
    push %rbx
    push %r12
    push %r13
    
    /* Save FP arguments on stack */
    movsd %xmm0, -8(%rbp)       /* dt */
    movsd %xmm1, -16(%rbp)      /* dx */
    movsd %xmm2, -24(%rbp)      /* c1 */
    movsd %xmm3, -32(%rbp)      /* c2 */
    movsd %xmm4, -40(%rbp)      /* c3 */
    movsd %xmm5, -48(%rbp)      /* smalldens */
    movsd %xmm6, -56(%rbp)      /* smalle */
    
    /* Precompute theta = c3 * dt */
    movsd -40(%rbp), %xmm0
    movsd -8(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)      /* theta */
    
    /* Precompute 1/dx */
    movsd -16(%rbp), %xmm0      /* dx */
    movsd .LC0(%rip), %xmm1     /* 1.0 */
    divsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)      /* 1/dx */
    
    xor %r12, %r12              /* i = 0 */
    
.loop_cells:
    cmp %rdi, %r12
    jge .loop_end
    
    /* Compute base indices */
    mov %r12, %rax
    imul $6, %rax               /* 6*i for state arrays */
    mov %r12, %r13
    imul $5, %r13               /* 5*i for flux array */
    
    /* Load U^0 from s0: rho0, vx0, vy0, vz0, q0 */
    movsd (%rsi,%rax,8), %xmm0  /* rho0 = s0[6*i + 0] */
    movsd 8(%rsi,%rax,8), %xmm1 /* vx0 = s0[6*i + 1] */
    movsd 16(%rsi,%rax,8), %xmm2 /* vy0 = s0[6*i + 2] */
    movsd 24(%rsi,%rax,8), %xmm3 /* vz0 = s0[6*i + 3] */
    movsd 32(%rsi,%rax,8), %xmm4 /* q0 = s0[6*i + 4] */
    
    /* Form conservative U^0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* m0x = rho0 * vx0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* m0y = rho0 * vy0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* m0z = rho0 * vz0 */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* E0 = rho0 * q0 */
    
    /* Save U^0 */
    movsd %xmm0, -80(%rbp)      /* rho0 */
    movsd %xmm1, -88(%rbp)      /* m0x */
    movsd %xmm2, -96(%rbp)      /* m0y */
    movsd %xmm3, -104(%rbp)     /* m0z */
    movsd %xmm4, -112(%rbp)     /* E0 */
    
    /* Load U^s from s */
    movsd (%rdx,%rax,8), %xmm0  /* rhos */
    movsd 8(%rdx,%rax,8), %xmm1 /* vxs */
    movsd 16(%rdx,%rax,8), %xmm2 /* vys */
    movsd 24(%rdx,%rax,8), %xmm3 /* vzs */
    movsd 32(%rdx,%rax,8), %xmm4 /* qs */
    
    /* Form conservative U^s */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm1          /* msx */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm2          /* msy */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm3          /* msz */
    movsd %xmm0, %xmm5
    mulsd %xmm5, %xmm4          /* Es */
    
    /* Save U^s */
    movsd %xmm0, -120(%rbp)     /* rhos */
    movsd %xmm1, -128(%rbp)     /* msx */
    movsd %xmm2, -136(%rbp)     /* msy */
    movsd %xmm3, -144(%rbp)     /* msz */
    movsd %xmm4, -152(%rbp)     /* Es */
    
    /* Load flux F^- (face i) and F^+ (face i+1) */
    mov %r13, %r8
    shl $3, %r8                 /* Convert to byte offset */
    
    movsd (%rcx,%r8), %xmm5     /* F-[0] mass */
    movsd 8(%rcx,%r8), %xmm6    /* F-[1] x-momentum */
    movsd 16(%rcx,%r8), %xmm7   /* F-[2] y-momentum */
    movsd 24(%rcx,%r8), %xmm8   /* F-[3] z-momentum */
    movsd 32(%rcx,%r8), %xmm9   /* F-[4] energy */
    
    /* F^+ at offset 5*8 = 40 from F^- */
    movsd 40(%rcx,%r8), %xmm10  /* F+[0] mass */
    movsd 48(%rcx,%r8), %xmm11  /* F+[1] x-momentum */
    movsd 56(%rcx,%r8), %xmm12  /* F+[2] y-momentum */
    movsd 64(%rcx,%r8), %xmm13  /* F+[3] z-momentum */
    movsd 72(%rcx,%r8), %xmm14  /* F+[4] energy */
    
    /* Compute DF = (F^+ - F^-) / dx */
    subsd %xmm5, %xmm10
    subsd %xmm6, %xmm11
    subsd %xmm7, %xmm12
    subsd %xmm8, %xmm13
    subsd %xmm9, %xmm14
    
    movsd -72(%rbp), %xmm5      /* 1/dx */
    mulsd %xmm5, %xmm10
    mulsd %xmm5, %xmm11
    mulsd %xmm5, %xmm12
    mulsd %xmm5, %xmm13
    mulsd %xmm5, %xmm14
    
    /* Save DF */
    movsd %xmm10, -160(%rbp)    /* DF_mass */
    movsd %xmm11, -168(%rbp)    /* DF_mx */
    movsd %xmm12, -176(%rbp)    /* DF_my */
    movsd %xmm13, -184(%rbp)    /* DF_mz */
    movsd %xmm14, -192(%rbp)    /* DF_E */
    
    /* Compute U = a*U^0 + b*U^s - theta*DF */
    movsd -24(%rbp), %xmm0      /* c1 (a) */
    movsd -32(%rbp), %xmm1      /* c2 (b) */
    movsd -64(%rbp), %xmm2      /* theta */
    
    /* rho~ = a*rho0 + b*rhos - theta*DF_mass */
    movsd -80(%rbp), %xmm3      /* rho0 */
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4          /* a*rho0 */
    movsd -120(%rbp), %xmm5     /* rhos */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6          /* b*rhos */
    addsd %xmm6, %xmm4
    movsd -160(%rbp), %xmm6     /* DF_mass */
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7          /* theta*DF_mass */
    subsd %xmm7, %xmm4          /* rho~ */
    movsd %xmm4, -80(%rbp)      /* store rho~ */
    
    /* m~x = a*m0x + b*msx - theta*DF_mx */
    movsd -88(%rbp), %xmm3      /* m0x */
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4          /* a*m0x */
    movsd -128(%rbp), %xmm5     /* msx */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6          /* b*msx */
    addsd %xmm6, %xmm4
    movsd -168(%rbp), %xmm6     /* DF_mx */
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm4          /* m~x */
    movsd %xmm4, -88(%rbp)
    
    /* m~y = a*m0y + b*msy - theta*DF_my */
    movsd -96(%rbp), %xmm3      /* m0y */
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd -136(%rbp), %xmm5     /* msy */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm4
    movsd -176(%rbp), %xmm6     /* DF_my */
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm4          /* m~y */
    movsd %xmm4, -96(%rbp)
    
    /* m~z = a*m0z + b*msz - theta*DF_mz */
    movsd -104(%rbp), %xmm3     /* m0z */
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd -144(%rbp), %xmm5     /* msz */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm4
    movsd -184(%rbp), %xmm6     /* DF_mz */
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm4          /* m~z */
    movsd %xmm4, -104(%rbp)
    
    /* E~ = a*E0 + b*Es - theta*DF_E */
    movsd -112(%rbp), %xmm3     /* E0 */
    movsd %xmm3, %xmm4
    mulsd %xmm0, %xmm4
    movsd -152(%rbp), %xmm5     /* Es */
    movsd %xmm5, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm4
    movsd -192(%rbp), %xmm6     /* DF_E */
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm4          /* E~ */
    movsd %xmm4, -112(%rbp)
    
    /* Now compute final values */
    movsd -80(%rbp), %xmm0      /* rho~ */
    movsd -48(%rbp), %xmm1      /* smalldens */
    movsd %xmm0, %xmm2
    maxsd %xmm1, %xmm2          /* rho+ = max(rho~, smalldens) */
    
    /* Compute 1/rho+ */
    movsd .LC0(%rip), %xmm3
    divsd %xmm2, %xmm3          /* 1/rho+ */
    
    /* u+ = m~ / rho+ */
    movsd -88(%rbp), %xmm4      /* m~x */
    mulsd %xmm3, %xmm4          /* u+x */
    
    movsd -96(%rbp), %xmm5      /* m~y */
    mulsd %xmm3, %xmm5          /* u+y */
    
    movsd -104(%rbp), %xmm6     /* m~z */
    mulsd %xmm3, %xmm6          /* u+z */
    
    /* q+ = max(smalle, E~/rho+) */
    movsd -112(%rbp), %xmm7     /* E~ */
    mulsd %xmm3, %xmm7          /* E~/rho+ */
    movsd -56(%rbp), %xmm8      /* smalle */
    maxsd %xmm8, %xmm7          /* q+ */
    
    /* k+ = (1/2)|u+|^2 */
    movsd %xmm4, %xmm9          /* u+x */
    mulsd %xmm9, %xmm9          /* (u+x)^2 */
    movsd %xmm5, %xmm10         /* u+y */
    mulsd %xmm10, %xmm10        /* (u+y)^2 */
    addsd %xmm10, %xmm9
    movsd %xmm6, %xmm10         /* u+z */
    mulsd %xmm10, %xmm10        /* (u+z)^2 */
    addsd %xmm10, %xmm9         /* |u+|^2 */
    
    movsd .LC1(%rip), %xmm10    /* 0.5 */
    mulsd %xmm10, %xmm9         /* k+ */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm7, %xmm10         /* q+ */
    subsd %xmm9, %xmm10         /* q+ - k+ */
    maxsd %xmm8, %xmm10         /* e+ */
    
    /* Store results in s[6*i] through s[6*i+5] */
    movsd %xmm2, (%rdx,%rax,8)  /* rho+ */
    movsd %xmm4, 8(%rdx,%rax,8) /* u+x */
    movsd %xmm5, 16(%rdx,%rax,8) /* u+y */
    movsd %xmm6, 24(%rdx,%rax,8) /* u+z */
    movsd %xmm7, 32(%rdx,%rax,8) /* q+ */
    movsd %xmm10, 40(%rdx,%rax,8) /* e+ */
    
    /* Next iteration */
    inc %r12
    jmp .loop_cells
    
.loop_end:
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 1.0
.LC1:
    .double 0.5
