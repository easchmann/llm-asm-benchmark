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
    sub $40, %rsp
    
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
    
    /* Additional constants on stack for easy access */
    sub $32, %rsp
    movsd %xmm5, (%rsp)      /* [rsp] = smalldens */
    movsd %xmm6, 8(%rsp)     /* [rsp+8] = smalle */
    
    /* Compute theta = c * dt */
    movsd 8(%rsp), %xmm0     /* xmm0 = c */
    movsd 16(%rsp), %xmm1    /* xmm1 = dt */
    mulsd %xmm1, %xmm0       /* xmm0 = theta = c * dt */
    movsd %xmm0, 16(%rsp)    /* [rsp+16] = theta */
    
    movsd 24(%rsp), %xmm2    /* xmm2 = 1/dx */
    movsd 8(%rsp), %xmm1     /* xmm1 = dx */
    movsd $1.0, %xmm0
    divsd %xmm1, %xmm0       /* xmm0 = 1/dx */
    movsd %xmm0, 24(%rsp)    /* [rsp+24] = 1/dx */
    
    /* Preload constants */
    movsd 0(%rsp), %xmm12    /* xmm12 = smalldens */
    movsd 8(%rsp), %xmm13    /* xmm13 = smalle */
    movsd 16(%rsp), %xmm14   /* xmm14 = theta */
    movsd 24(%rsp), %xmm15   /* xmm15 = 1/dx */
    movsd 32(%rsp), %xmm11   /* xmm11 = c1 (a) */
    movsd 40(%rsp), %xmm10   /* xmm10 = c2 (b) */
    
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
    
    /* Compute conservative vector U^0 */
    movapd %xmm0, %xmm5     /* rho0 */
    mulsd %xmm1, %xmm5      /* rho0*vx0 for mx0 */
    movapd %xmm0, %xmm6     /* rho0 */
    mulsd %xmm2, %xmm6      /* rho0*vy0 for my0 */
    movapd %xmm0, %xmm7     /* rho0 */
    mulsd %xmm3, %xmm7      /* rho0*vz0 for mz0 */
    movapd %xmm0, %xmm8     /* rho0 */
    mulsd %xmm4, %xmm8      /* rho0*q0 for E0 */
    
    /* Load s[6*i + 0..5] (density, vx, vy, vz, q, e) */
    movsd 0(%r14, %rax, 8), %xmm9   /* rhos = s[6i] */
    
    movsd 8(%r14, %rax, 8), %xmm0   /* vxs = s[6i+1] */
    movapd %xmm9, %xmm1
    mulsd %xmm0, %xmm1              /* rhos*vxs for mxs */
    
    movsd 16(%r14, %rax, 8), %xmm0  /* vys = s[6i+2] */
    movapd %xmm9, %xmm2
    mulsd %xmm0, %xmm2              /* rhos*vys for mys */
    
    movsd 24(%r14, %rax, 8), %xmm0  /* vzs = s[6i+3] */
    movapd %xmm9, %xmm3
    mulsd %xmm0, %xmm3              /* rhos*vzs for mzs */
    
    movsd 32(%r14, %rax, 8), %xmm0  /* qs = s[6i+4] */
    movapd %xmm9, %xmm4
    mulsd %xmm0, %xmm4              /* rhos*qs for Es */
    
    /* Now compute flux contributions: (DF)_w = (F^+ - F^-) / dx */
    /* Face i (left): face index = i */
    mov %r8, %r9
    mov $5, %rax
    imul %r9, %rax               /* rax = 5*i (flux index for face i) */
    
    /* Load flux at face i */
    movsd 0(%r15, %rax, 8), %xmm0   /* flux_mass_i */
    movsd 8(%r15, %rax, 8), %xmm1   /* flux_mx_i */
    movsd 16(%r15, %rax, 8), %xmm2  /* flux_my_i */
    movsd 24(%r15, %rax, 8), %xmm3  /* flux_mz_i */
    movsd 32(%r15, %rax, 8), %xmm4  /* flux_E_i */
    
    /* Face i+1 (right): face index = i+1 */
    mov %r8, %r9
    inc %r9
    mov $5, %rax
    imul %r9, %rax               /* rax = 5*(i+1) */
    
    /* Load flux at face i+1 */
    movsd 0(%r15, %rax, 8), %xmm0   /* flux_mass_ip1 */
    movsd 8(%r15, %rax, 8), %xmm1   /* flux_mx_ip1 */
    movsd 16(%r15, %rax, 8), %xmm2  /* flux_my_ip1 */
    movsd 24(%r15, %rax, 8), %xmm3  /* flux_mz_ip1 */
    movsd 32(%r15, %rax, 8), %xmm4  /* flux_E_ip1 */
    
    /* Reload face i flux and compute differences */
    mov %r8, %r9
    mov $5, %rax
    imul %r9, %rax
    
    movsd 0(%r15, %rax, 8), %xmm5   /* flux_mass_i */
    subsd %xmm5, %xmm0              /* dF_mass = flux_mass_ip1 - flux_mass_i */
    mulsd %xmm15, %xmm0             /* dF_mass / dx */
    
    movsd 8(%r15, %rax, 8), %xmm5   /* flux_mx_i */
    subsd %xmm5, %xmm1              /* dF_mx = flux_mx_ip1 - flux_mx_i */
    mulsd %xmm15, %xmm1             /* dF_mx / dx */
    
    movsd 16(%r15, %rax, 8), %xmm5  /* flux_my_i */
    subsd %xmm5, %xmm2              /* dF_my = flux_my_ip1 - flux_my_i */
    mulsd %xmm15, %xmm2             /* dF_my / dx */
    
    movsd 24(%r15, %rax, 8), %xmm5  /* flux_mz_i */
    subsd %xmm5, %xmm3              /* dF_mz = flux_mz_ip1 - flux_mz_i */
    mulsd %xmm15, %xmm3             /* dF_mz / dx */
    
    movsd 32(%r15, %rax, 8), %xmm5  /* flux_E_i */
    subsd %xmm5, %xmm4              /* dF_E = flux_E_ip1 - flux_E_i */
    mulsd %xmm15, %xmm4             /* dF_E / dx */
    
    /* Save dF values to stack for reuse */
    movsd %xmm0, -80(%rsp)   /* dF_mass */
    movsd %xmm1, -72(%rsp)   /* dF_mx */
    movsd %xmm2, -64(%rsp)   /* dF_my */
    movsd %xmm3, -56(%rsp)   /* dF_mz */
    movsd %xmm4, -48(%rsp)   /* dF_E */
    
    /* Recompute U^0 and U^s conservative vectors carefully */
    mov $6, %rax
    imul %r8, %rax
    
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 */
    movsd 32(%r13, %rax, 8), %xmm1  /* q0 */
    
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              /* E0 = rho0 * q0 */
    
    movsd 0(%r14, %rax, 8), %xmm3   /* rhos */
    movsd 32(%r14, %rax, 8), %xmm4  /* qs */
    
    movapd %xmm3, %xmm5
    mulsd %xmm4, %xmm5              /* Es = rhos * qs */
    
    /* U = a*U^0 + b*U^s - theta*DF */
    /* rho~ = a*rho0 + b*rhos - theta*dF_mass */
    movapd %xmm11, %xmm6            /* a */
    mulsd %xmm0, %xmm6              /* a*rho0 */
    
    movapd %xmm10, %xmm7            /* b */
    mulsd %xmm3, %xmm7              /* b*rhos */
    addsd %xmm7, %xmm6              /* a*rho0 + b*rhos */
    
    movsd -80(%rsp), %xmm7          /* dF_mass */
    mulsd %xmm14, %xmm7             /* theta * dF_mass */
    subsd %xmm7, %xmm6              /* rho~ */
    
    movsd %xmm6, -40(%rsp)   /* rho~ */
    
    /* m~ = a*m^0 + b*m^s - theta*dF_m */
    /* m^0 = rho0*u0 */
    movsd 8(%r13, %rax, 8), %xmm0   /* vx0 */
    movsd 16(%r13, %rax, 8), %xmm1  /* vy0 */
    movsd 24(%r13, %rax, 8), %xmm2  /* vz0 */
    
    movsd 0(%r13, %rax, 8), %xmm3   /* rho0 */
    movapd %xmm3, %xmm4
    mulsd %xmm0, %xmm4              /* mx0 = rho0*vx0 */
    
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5              /* my0 = rho0*vy0 */
    
    movapd %xmm3, %xmm6
    mulsd %xmm2, %xmm6              /* mz0 = rho0*vz0 */
    
    /* m^s = rhos*us */
    movsd 8(%r14, %rax, 8), %xmm0   /* vxs */
    movsd 16(%r14, %rax, 8), %xmm1  /* vys */
    movsd 24(%r14, %rax, 8), %xmm2  /* vzs */
    
    movsd 0(%r14, %rax, 8), %xmm3   /* rhos */
    movapd %xmm3, %xmm7
    mulsd %xmm0, %xmm7              /* mxs */
    
    movapd %xmm3, %xmm8
    mulsd %xmm1, %xmm8              /* mys */
    
    movapd %xmm3, %xmm9
    mulsd %xmm2, %xmm9              /* mzs */
    
    /* mx~ = a*mx0 + b*mxs - theta*dF_mx */
    movapd %xmm11, %xmm0            /* a */
    mulsd %xmm4, %xmm0              /* a*mx0 */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm7, %xmm2              /* b*mxs */
    addsd %xmm2, %xmm0              /* a*mx0 + b*mxs */
    
    movsd -72(%rsp), %xmm2          /* dF_mx */
    mulsd %xmm14, %xmm2             /* theta*dF_mx */
    subsd %xmm2, %xmm0              /* mx~ */
    movsd %xmm0, -32(%rsp)   /* mx~ */
    
    /* my~ = a*my0 + b*mys - theta*dF_my */
    movapd %xmm11, %xmm0            /* a */
    mulsd %xmm5, %xmm0              /* a*my0 */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm8, %xmm2              /* b*mys */
    addsd %xmm2, %xmm0              /* a*my0 + b*mys */
    
    movsd -64(%rsp), %xmm2          /* dF_my */
    mulsd %xmm14, %xmm2             /* theta*dF_my */
    subsd %xmm2, %xmm0              /* my~ */
    movsd %xmm0, -24(%rsp)   /* my~ */
    
    /* mz~ = a*mz0 + b*mzs - theta*dF_mz */
    movapd %xmm11, %xmm0            /* a */
    mulsd %xmm6, %xmm0              /* a*mz0 */
    movapd %xmm10, %xmm2            /* b */
    mulsd %xmm9, %xmm2              /* b*mzs */
    addsd %xmm2, %xmm0              /* a*mz0 + b*mzs */
    
    movsd -56(%rsp), %xmm2          /* dF_mz */
    mulsd %xmm14, %xmm2             /* theta*dF_mz */
    subsd %xmm2, %xmm0              /* mz~ */
    movsd %xmm0, -16(%rsp)   /* mz~ */
    
    /* E~ = a*E0 + b*Es - theta*dF_E */
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 */
    movsd 32(%r13, %rax, 8), %xmm1  /* q0 */
    movapd %xmm0, %xmm2
    mulsd %xmm1, %xmm2              /* E0 = rho0*q0 */
    
    movsd 0(%r14, %rax, 8), %xmm0   /* rhos */
    movsd 32(%r14, %rax, 8), %xmm1  /* qs */
    movapd %xmm0, %xmm3
    mulsd %xmm1, %xmm3              /* Es = rhos*qs */
    
    movapd %xmm11, %xmm0            /* a */
    mulsd %xmm2, %xmm0              /* a*E0 */
    movapd %xmm10, %xmm4            /* b */
    mulsd %xmm3, %xmm4              /* b*Es */
    addsd %xmm4, %xmm0              /* a*E0 + b*Es */
    
    movsd -48(%rsp), %xmm4          /* dF_E */
    mulsd %xmm14, %xmm4             /* theta*dF_E */
    subsd %xmm4, %xmm0              /* E~ */
    movsd %xmm0, -8(%rsp)    /* E~ */
    
    /* Now compute final values */
    movsd -40(%rsp), %xmm0   /* rho~ */
    movsd %xmm12, %xmm1      /* smalldens */
    maxsd %xmm1, %xmm0       /* rho+ = max(rho~, smalldens) */
    movsd %xmm0, -40(%rsp)   /* rho+ */
    
    /* u+ = m~ / rho+ */
    movsd -32(%rsp), %xmm1   /* mx~ */
    divsd %xmm0, %xmm1       /* vx+ */
    
    movsd -24(%rsp), %xmm2   /* my~ */
    divsd %xmm0, %xmm2       /* vy+ */
    
    movsd -16(%rsp), %xmm3   /* mz~ */
    divsd %xmm0, %xmm3       /* vz+ */
    
    /* q+ = max(smalle, E~ / rho+) */
    movsd -8(%rsp), %xmm4    /* E~ */
    divsd %xmm0, %xmm4       /* E~ / rho+ */
    movsd %xmm13, %xmm5      /* smalle */
    maxsd %xmm5, %xmm4       /* q+ */
    
    /* k+ = 0.5 * |u+|^2 */
    movapd %xmm1, %xmm6      /* vx+ */
    mulsd %xmm6, %xmm6       /* vx+^2 */
    movapd %xmm2, %xmm7      /* vy+ */
    mulsd %xmm7, %xmm7       /* vy+^2 */
    addsd %xmm7, %xmm6       /* vx+^2 + vy+^2 */
    movapd %xmm3, %xmm7      /* vz+ */
    mulsd %xmm7, %xmm7       /* vz+^2 */
    addsd %xmm7, %xmm6       /* |u+|^2 */
    movsd $0.5, %xmm7
    mulsd %xmm7, %xmm6       /* k+ = 0.5*|u+|^2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movapd %xmm4, %xmm7      /* q+ */
    subsd %xmm6, %xmm7       /* q+ - k+ */
    movsd %xmm13, %xmm8      /* smalle */
    maxsd %xmm8, %xmm7       /* e+ */
    
    /* Store results in s[6*i + 0..5] */
    mov $6, %rax
    imul %r8, %rax
    
    movsd %xmm0, 0(%r14, %rax, 8)   /* s[6i] = rho+ */
    movsd %xmm1, 8(%r14, %rax, 8)   /* s[6i+1] = vx+ */
    movsd %xmm2, 16(%r14, %rax, 8)  /* s[6i+2] = vy+ */
    movsd %xmm3, 24(%r14, %rax, 8)  /* s[6i+3] = vz+ */
    movsd %xmm4, 32(%r14, %rax, 8)  /* s[6i+4] = q+ */
    movsd %xmm7, 40(%r14, %rax, 8)  /* s[6i+5] = e+ */
    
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
