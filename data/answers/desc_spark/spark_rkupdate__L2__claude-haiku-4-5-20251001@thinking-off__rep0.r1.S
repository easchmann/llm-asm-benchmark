.file "spark_rkupdate.S"
.text
.globl spark_rkupdate

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Calling convention (System V AMD64 ABI):
 * rdi: n
 * rsi: s0
 * rdx: s
 * rcx: flux
 * xmm0: dt
 * xmm1: dx
 * xmm2: c1
 * xmm3: c2
 * xmm4: c3
 * xmm5: smalldens
 * xmm6: smalle
 */

spark_rkupdate:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $72, %rsp
    
    /* Save arguments */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = s0 */
    mov %rdx, %r14           /* r14 = s */
    mov %rcx, %r15           /* r15 = flux */
    
    movsd %xmm0, (%rsp)      /* [rsp] = dt */
    movsd %xmm1, 8(%rsp)     /* [rsp+8] = dx */
    movsd %xmm2, 16(%rsp)    /* [rsp+16] = c1 (a) */
    movsd %xmm3, 24(%rsp)    /* [rsp+24] = c2 (b) */
    movsd %xmm4, 32(%rsp)    /* [rsp+32] = c3 (c) */
    movsd %xmm5, 40(%rsp)    /* [rsp+40] = smalldens */
    movsd %xmm6, 48(%rsp)    /* [rsp+48] = smalle */
    
    /* Compute theta = c3 * dt */
    movsd 32(%rsp), %xmm0    /* xmm0 = c3 */
    movsd (%rsp), %xmm1      /* xmm1 = dt */
    mulsd %xmm1, %xmm0       /* xmm0 = theta = c3 * dt */
    movsd %xmm0, 56(%rsp)    /* [rsp+56] = theta */
    
    /* Compute 1/dx */
    movsd 8(%rsp), %xmm1     /* xmm1 = dx */
    movsd $1.0, %xmm0        /* Load 1.0 - use divsd to create it */
    xorpd %xmm0, %xmm0       /* Clear xmm0 */
    movsd $1.0, %xmm2        /* Create 1.0 by setting it carefully */
    
    /* Alternative: use a precomputed 1.0 */
    mov $1, %rax
    cvtsi2sd %rax, %xmm0     /* Convert integer 1 to double */
    divsd %xmm1, %xmm0       /* xmm0 = 1/dx */
    movsd %xmm0, 64(%rsp)    /* [rsp+64] = 1/dx */
    
    /* Preload constants into registers */
    movsd 40(%rsp), %xmm12   /* xmm12 = smalldens */
    movsd 48(%rsp), %xmm13   /* xmm13 = smalle */
    movsd 56(%rsp), %xmm14   /* xmm14 = theta */
    movsd 64(%rsp), %xmm15   /* xmm15 = 1/dx */
    movsd 16(%rsp), %xmm11   /* xmm11 = c1 (a) */
    movsd 24(%rsp), %xmm10   /* xmm10 = c2 (b) */
    
    xor %r8, %r8             /* i = 0 */
    
.loop_cells:
    cmp %r12, %r8
    jge .end
    
    /* Load s0[6*i + 0..5] (density, vx, vy, vz, q, e) */
    mov $6, %rax
    imul %r8, %rax           /* rax = 6*i */
    
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 = s0[6i] */
    movsd 8(%r13, %rax, 8), %xmm1   /* vx0 = s0[6i+1] */
    movsd 16(%r13, %rax, 8), %xmm2  /* vy0 = s0[6i+2] */
    movsd 24(%r13, %rax, 8), %xmm3  /* vz0 = s0[6i+3] */
    movsd 32(%r13, %rax, 8), %xmm4  /* q0 = s0[6i+4] */
    
    /* Load s[6*i + 0..5] (density, vx, vy, vz, q, e) */
    movsd 0(%r14, %rax, 8), %xmm9   /* rhos = s[6i] */
    
    /* Compute flux differences */
    /* Face i (left): face index = i */
    mov %r8, %r9
    mov $5, %rax
    imul %r9, %rax               /* rax = 5*i (flux index for face i) */
    
    /* Load flux at face i+1 */
    mov %r8, %r9
    add $1, %r9
    mov $5, %rbx
    imul %r9, %rbx               /* rbx = 5*(i+1) */
    
    movsd 0(%r15, %rbx, 8), %xmm0   /* flux_mass_ip1 */
    movsd 0(%r15, %rax, 8), %xmm5   /* flux_mass_i */
    subsd %xmm5, %xmm0              /* dF_mass = flux_mass_ip1 - flux_mass_i */
    mulsd %xmm15, %xmm0             /* dF_mass / dx */
    movsd %xmm0, -80(%rsp)   /* dF_mass */
    
    movsd 8(%r15, %rbx, 8), %xmm1   /* flux_mx_ip1 */
    movsd 8(%r15, %rax, 8), %xmm5   /* flux_mx_i */
    subsd %xmm5, %xmm1              /* dF_mx */
    mulsd %xmm15, %xmm1             /* dF_mx / dx */
    movsd %xmm1, -72(%rsp)   /* dF_mx */
    
    movsd 16(%r15, %rbx, 8), %xmm2  /* flux_my_ip1 */
    movsd 16(%r15, %rax, 8), %xmm5  /* flux_my_i */
    subsd %xmm5, %xmm2              /* dF_my */
    mulsd %xmm15, %xmm2             /* dF_my / dx */
    movsd %xmm2, -64(%rsp)   /* dF_my */
    
    movsd 24(%r15, %rbx, 8), %xmm3  /* flux_mz_ip1 */
    movsd 24(%r15, %rax, 8), %xmm5  /* flux_mz_i */
    subsd %xmm5, %xmm3              /* dF_mz */
    mulsd %xmm15, %xmm3             /* dF_mz / dx */
    movsd %xmm3, -56(%rsp)   /* dF_mz */
    
    movsd 32(%r15, %rbx, 8), %xmm4  /* flux_E_ip1 */
    movsd 32(%r15, %rax, 8), %xmm5  /* flux_E_i */
    subsd %xmm5, %xmm4              /* dF_E */
    mulsd %xmm15, %xmm4             /* dF_E / dx */
    movsd %xmm4, -48(%rsp)   /* dF_E */
    
    /* Reload s0 and s values */
    mov $6, %rax
    imul %r8, %rax
    
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 */
    movsd 8(%r13, %rax, 8), %xmm1   /* vx0 */
    movsd 16(%r13, %rax, 8), %xmm2  /* vy0 */
    movsd 24(%r13, %rax, 8), %xmm3  /* vz0 */
    movsd 32(%r13, %rax, 8), %xmm4  /* q0 */
    
    movsd 0(%r14, %rax, 8), %xmm5   /* rhos */
    movsd 8(%r14, %rax, 8), %xmm6   /* vxs */
    movsd 16(%r14, %rax, 8), %xmm7  /* vys */
    movsd 24(%r14, %rax, 8), %xmm8  /* vzs */
    movsd 32(%r14, %rax, 8), %xmm9  /* qs */
    
    /* Compute m^0 = rho0 * u0 */
    movapd %xmm0, %xmm1_tmp
    mulsd %xmm1, %xmm1_tmp      /* mx0 = rho0*vx0 */
    /* Can't use temporary names, use memory instead */
    
    movapd %xmm0, %xmm1         /* rho0 */
    movsd 8(%r13, %rax, 8), %xmm2   /* vx0 */
    mulsd %xmm2, %xmm1         /* mx0 = rho0*vx0 */
    movsd %xmm1, -40(%rsp)   /* mx0 */
    
    movsd 0(%r13, %rax, 8), %xmm1   /* rho0 */
    movsd 16(%r13, %rax, 8), %xmm2  /* vy0 */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* my0 = rho0*vy0 */
    movsd %xmm3, -32(%rsp)   /* my0 */
    
    movsd 0(%r13, %rax, 8), %xmm1   /* rho0 */
    movsd 24(%r13, %rax, 8), %xmm2  /* vz0 */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* mz0 = rho0*vz0 */
    movsd %xmm3, -24(%rsp)   /* mz0 */
    
    movsd 0(%r13, %rax, 8), %xmm1   /* rho0 */
    movsd 32(%r13, %rax, 8), %xmm2  /* q0 */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* E0 = rho0*q0 */
    movsd %xmm3, -16(%rsp)   /* E0 */
    
    /* Compute m^s = rhos * us */
    movsd 0(%r14, %rax, 8), %xmm1   /* rhos */
    movsd 8(%r14, %rax, 8), %xmm2   /* vxs */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* mxs */
    movsd %xmm3, -8(%rsp)    /* mxs */
    
    movsd 0(%r14, %rax, 8), %xmm1   /* rhos */
    movsd 16(%r14, %rax, 8), %xmm2  /* vys */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* mys */
    movsd %xmm3, (%rsp)      /* mys - reuse [rsp] */
    
    movsd 0(%r14, %rax, 8), %xmm1   /* rhos */
    movsd 24(%r14, %rax, 8), %xmm2  /* vzs */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* mzs */
    movsd %xmm3, 8(%rsp)     /* mzs */
    
    movsd 0(%r14, %rax, 8), %xmm1   /* rhos */
    movsd 32(%r14, %rax, 8), %xmm2  /* qs */
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3              /* Es */
    movsd %xmm3, 16(%rsp)    /* Es */
    
    /* Compute U = a*U^0 + b*U^s - theta*DF */
    /* rho~ = a*rho0 + b*rhos - theta*dF_mass */
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 */
    movapd %xmm11, %xmm1            /* a */
    mulsd %xmm0, %xmm1              /* a*rho0 */
    
    movsd 0(%r14, %rax, 8), %xmm0   /* rhos */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm0, %xmm2              /* b*rhos */
    addsd %xmm2, %xmm1              /* a*rho0 + b*rhos */
    
    movsd -80(%rsp), %xmm2          /* dF_mass */
    mulsd %xmm14, %xmm2             /* theta * dF_mass */
    subsd %xmm2, %xmm1              /* rho~ */
    movsd %xmm1, 24(%rsp)   /* rho~ */
    
    /* mx~ = a*mx0 + b*mxs - theta*dF_mx */
    movsd -40(%rsp), %xmm0          /* mx0 */
    movapd %xmm11, %xmm1            /* a */
    mulsd %xmm0, %xmm1              /* a*mx0 */
    
    movsd -8(%rsp), %xmm0           /* mxs */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm0, %xmm2              /* b*mxs */
    addsd %xmm2, %xmm1              /* a*mx0 + b*mxs */
    
    movsd -72(%rsp), %xmm2          /* dF_mx */
    mulsd %xmm14, %xmm2             /* theta*dF_mx */
    subsd %xmm2, %xmm1              /* mx~ */
    movsd %xmm1, 32(%rsp)   /* mx~ */
    
    /* my~ = a*my0 + b*mys - theta*dF_my */
    movsd -32(%rsp), %xmm0          /* my0 */
    movapd %xmm11, %xmm1            /* a */
    mulsd %xmm0, %xmm1              /* a*my0 */
    
    movsd (%rsp), %xmm0             /* mys */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm0, %xmm2              /* b*mys */
    addsd %xmm2, %xmm1              /* a*my0 + b*mys */
    
    movsd -64(%rsp), %xmm2          /* dF_my */
    mulsd %xmm14, %xmm2             /* theta*dF_my */
    subsd %xmm2, %xmm1              /* my~ */
    movsd %xmm1, 40(%rsp)   /* my~ */
    
    /* mz~ = a*mz0 + b*mzs - theta*dF_mz */
    movsd -24(%rsp), %xmm0          /* mz0 */
    movapd %xmm11, %xmm1            /* a */
    mulsd %xmm0, %xmm1              /* a*mz0 */
    
    movsd 8(%rsp), %xmm0            /* mzs */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm0, %xmm2              /* b*mzs */
    addsd %xmm2, %xmm1              /* a*mz0 + b*mzs */
    
    movsd -56(%rsp), %xmm2          /* dF_mz */
    mulsd %xmm14, %xmm2             /* theta*dF_mz */
    subsd %xmm2, %xmm1              /* mz~ */
    movsd %xmm1, 48(%rsp)   /* mz~ */
    
    /* E~ = a*E0 + b*Es - theta*dF_E */
    movsd -16(%rsp), %xmm0          /* E0 */
    movapd %xmm11, %xmm1            /* a */
    mulsd %xmm0, %xmm1              /* a*E0 */
    
    movsd 16(%rsp), %xmm0           /* Es */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm0, %xmm2              /* b*Es */
    addsd %xmm2, %xmm1              /* a*E0 + b*Es */
    
    movsd -48(%rsp), %xmm2          /* dF_E */
    mulsd %xmm14, %xmm2             /* theta*dF_E */
    subsd %xmm2, %xmm1              /* E~ */
    movsd %xmm1, 56(%rsp)   /* E~ */
    
    /* Now compute final values */
    movsd 24(%rsp), %xmm0   /* rho~ */
    movsd %xmm12, %xmm1     /* smalldens */
    maxsd %xmm1, %xmm0      /* rho+ = max(rho~, smalldens) */
    movsd %xmm0, 24(%rsp)   /* rho+ */
    
    /* u+ = m~ / rho+ */
    movsd 32(%rsp), %xmm1   /* mx~ */
    divsd %xmm0, %xmm1      /* vx+ */
    
    movsd 40(%rsp), %xmm2   /* my~ */
    divsd %xmm0, %xmm2      /* vy+ */
    
    movsd 48(%rsp), %xmm3   /* mz~ */
    divsd %xmm0, %xmm3      /* vz+ */
    
    /* q+ = max(smalle, E~ / rho+) */
    movsd 56(%rsp), %xmm4   /* E~ */
    divsd %xmm0, %xmm4      /* E~ / rho+ */
    movsd %xmm13, %xmm5     /* smalle */
    maxsd %xmm5, %xmm4      /* q+ */
    
    /* k+ = 0.5 * |u+|^2 */
    movapd %xmm1, %xmm6     /* vx+ */
    mulsd %xmm6, %xmm6      /* vx+^2 */
    movapd %xmm2, %xmm7     /* vy+ */
    mulsd %xmm7, %xmm7      /* vy+^2 */
    addsd %xmm7, %xmm6      /* vx+^2 + vy+^2 */
    movapd %xmm3, %xmm7     /* vz+ */
    mulsd %xmm7, %xmm7      /* vz+^2 */
    addsd %xmm7, %xmm6      /* |u+|^2 */
    
    /* Multiply by 0.5 */
    mov $1, %rax
    cvtsi2sd %rax, %xmm7    /* Convert 1 to double */
    mov $1, %rax
    cvtsi2sd %rax, %xmm9    /* Convert 1 to double */
    addsd %xmm9, %xmm7      /* 1.0 + 1.0 = 2.0 */
    movsd $1.0, %xmm9       /* Try to get 1.0 using divsd */
    /* Use a different approach: store 0.5 on stack */
    mov $2, %rax
    cvtsi2sd %rax, %xmm7    /* Convert 2 to double: 2.0 */
    movsd $1.0, %xmm9       /* We'll compute 1/2 differently */
    
    /* Simpler: use the fact that we can divide */
    movsd %xmm6, %xmm7      /* |u+|^2 */
    mov $2, %rax
    cvtsi2sd %rax, %xmm9    /* xmm9 = 2.0 */
    divsd %xmm9, %xmm7      /* xmm7 = k+ = |u+|^2 / 2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movapd %xmm4, %xmm8     /* q+ */
    subsd %xmm7, %xmm8      /* q+ - k+ */
    movsd %xmm13, %xmm9     /* smalle */
    maxsd %xmm9, %xmm8      /* e+ */
    
    /* Store results in s[6*i + 0..5] */
    mov $6, %rax
    imul %r8, %rax
    
    movsd 24(%rsp), %xmm0   /* rho+ */
    movsd %xmm0, 0(%r14, %rax, 8)   /* s[6i] = rho+ */
    movsd %xmm1, 8(%r14, %rax, 8)   /* s[6i+1] = vx+ */
    movsd %xmm2, 16(%r14, %rax, 8)  /* s[6i+2] = vy+ */
    movsd %xmm3, 24(%r14, %rax, 8)  /* s[6i+3] = vz+ */
    movsd %xmm4, 32(%r14, %rax, 8)  /* s[6i+4] = q+ */
    movsd %xmm8, 40(%r14, %rax, 8)  /* s[6i+5] = e+ */
    
    inc %r8
    jmp .loop_cells
    
.end:
    add $72, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
