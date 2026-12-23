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
    sub $80, %rsp
    
    /* Save arguments on stack */
    movsd %xmm0, (%rsp)      /* [rsp] = dt */
    movsd %xmm1, 8(%rsp)     /* [rsp+8] = dx */
    movsd %xmm2, 16(%rsp)    /* [rsp+16] = c1 (a) */
    movsd %xmm3, 24(%rsp)    /* [rsp+24] = c2 (b) */
    movsd %xmm4, 32(%rsp)    /* [rsp+32] = c3 (c) */
    movsd %xmm5, 40(%rsp)    /* [rsp+40] = smalldens */
    movsd %xmm6, 48(%rsp)    /* [rsp+48] = smalle */
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = s0 */
    mov %rdx, %r14           /* r14 = s */
    mov %rcx, %r15           /* r15 = flux */
    
    /* Compute theta = c3 * dt */
    movsd 32(%rsp), %xmm0    /* xmm0 = c3 */
    movsd (%rsp), %xmm1      /* xmm1 = dt */
    mulsd %xmm1, %xmm0       /* xmm0 = theta = c3 * dt */
    movsd %xmm0, 56(%rsp)    /* [rsp+56] = theta */
    
    /* Compute 1/dx */
    mov $1, %rax
    cvtsi2sd %rax, %xmm0     /* xmm0 = 1.0 */
    movsd 8(%rsp), %xmm1     /* xmm1 = dx */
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
    
    /* Compute m^0 = rho0 * u0 */
    movsd %xmm0, %xmm9      /* rho0 */
    mulsd %xmm1, %xmm9      /* mx0 = rho0*vx0 */
    movsd %xmm9, -48(%rsp)   /* mx0 */
    
    movsd 0(%r13, %rax, 8), %xmm9   /* rho0 */
    mulsd %xmm2, %xmm9      /* my0 = rho0*vy0 */
    movsd %xmm9, -40(%rsp)   /* my0 */
    
    movsd 0(%r13, %rax, 8), %xmm9   /* rho0 */
    mulsd %xmm3, %xmm9      /* mz0 = rho0*vz0 */
    movsd %xmm9, -32(%rsp)   /* mz0 */
    
    movsd 0(%r13, %rax, 8), %xmm9   /* rho0 */
    mulsd %xmm4, %xmm9      /* E0 = rho0*q0 */
    movsd %xmm9, -24(%rsp)   /* E0 */
    
    /* Load s[6*i + 0..5] */
    movsd 0(%r14, %rax, 8), %xmm5   /* rhos */
    movsd 8(%r14, %rax, 8), %xmm6   /* vxs */
    movsd 16(%r14, %rax, 8), %xmm7  /* vys */
    movsd 24(%r14, %rax, 8), %xmm8  /* vzs */
    movsd 32(%r14, %rax, 8), %xmm9  /* qs */
    
    /* Compute m^s = rhos * us */
    movsd %xmm5, %xmm0     /* rhos */
    mulsd %xmm6, %xmm0     /* mxs */
    movsd %xmm0, -16(%rsp)   /* mxs */
    
    movsd %xmm5, %xmm0     /* rhos */
    mulsd %xmm7, %xmm0     /* mys */
    movsd %xmm0, -8(%rsp)    /* mys */
    
    movsd %xmm5, %xmm0     /* rhos */
    mulsd %xmm8, %xmm0     /* mzs */
    movsd %xmm0, (%rsp)      /* mzs */
    
    movsd %xmm5, %xmm0     /* rhos */
    mulsd %xmm9, %xmm0     /* Es */
    movsd %xmm0, 8(%rsp)     /* Es */
    
    /* Compute flux differences */
    /* Face i: rax = 5*i */
    mov %r8, %rbx
    mov $5, %rcx
    imul %rbx, %rcx          /* rcx = 5*i (flux index for face i) */
    
    /* Face i+1: rbx = 5*(i+1) */
    mov %r8, %rbx
    add $1, %rbx
    mov $5, %rdx
    imul %rbx, %rdx          /* rdx = 5*(i+1) */
    
    movsd 0(%r15, %rdx, 8), %xmm0   /* flux_mass_ip1 */
    movsd 0(%r15, %rcx, 8), %xmm1   /* flux_mass_i */
    subsd %xmm1, %xmm0              /* dF_mass */
    mulsd %xmm15, %xmm0             /* dF_mass / dx */
    movsd %xmm0, 16(%rsp)    /* dF_mass */
    
    movsd 8(%r15, %rdx, 8), %xmm0   /* flux_mx_ip1 */
    movsd 8(%r15, %rcx, 8), %xmm1   /* flux_mx_i */
    subsd %xmm1, %xmm0              /* dF_mx */
    mulsd %xmm15, %xmm0             /* dF_mx / dx */
    movsd %xmm0, 24(%rsp)    /* dF_mx */
    
    movsd 16(%r15, %rdx, 8), %xmm0  /* flux_my_ip1 */
    movsd 16(%r15, %rcx, 8), %xmm1  /* flux_my_i */
    subsd %xmm1, %xmm0              /* dF_my */
    mulsd %xmm15, %xmm0             /* dF_my / dx */
    movsd %xmm0, 32(%rsp)    /* dF_my */
    
    movsd 24(%r15, %rdx, 8), %xmm0  /* flux_mz_ip1 */
    movsd 24(%r15, %rcx, 8), %xmm1  /* flux_mz_i */
    subsd %xmm1, %xmm0              /* dF_mz */
    mulsd %xmm15, %xmm0             /* dF_mz / dx */
    movsd %xmm0, 40(%rsp)    /* dF_mz */
    
    movsd 32(%r15, %rdx, 8), %xmm0  /* flux_E_ip1 */
    movsd 32(%r15, %rcx, 8), %xmm1  /* flux_E_i */
    subsd %xmm1, %xmm0              /* dF_E */
    mulsd %xmm15, %xmm0             /* dF_E / dx */
    movsd %xmm0, 48(%rsp)    /* dF_E */
    
    /* Compute U = a*U^0 + b*U^s - theta*DF */
    /* rho~ = a*rho0 + b*rhos - theta*dF_mass */
    mov $6, %rax
    imul %r8, %rax
    
    movsd 0(%r13, %rax, 8), %xmm0   /* rho0 */
    movsd %xmm11, %xmm1             /* a */
    mulsd %xmm0, %xmm1              /* a*rho0 */
    
    movsd 0(%r14, %rax, 8), %xmm0   /* rhos */
    movsd %xmm10, %xmm2             /* b */
    mulsd %xmm0, %xmm2              /* b*rhos */
    addsd %xmm2, %xmm1              /* a*rho0 + b*rhos */
    
    movsd 16(%rsp), %xmm2           /* dF_mass */
    movsd %xmm14, %xmm3             /* theta */
    mulsd %xmm3, %xmm2              /* theta * dF_mass */
    subsd %xmm2, %xmm1              /* rho~ */
    movsd %xmm1, 56(%rsp)    /* rho~ */
    
    /* mx~ = a*mx0 + b*mxs - theta*dF_mx */
    movsd -48(%rsp), %xmm0          /* mx0 */
    movsd %xmm11, %xmm1             /* a */
    mulsd %xmm0, %xmm1              /* a*mx0 */
    
    movsd -16(%rsp), %xmm0          /* mxs */
    movsd %xmm10, %xmm2             /* b */
    mulsd %xmm0, %xmm2              /* b*mxs */
    addsd %xmm2, %xmm1              /* a*mx0 + b*mxs */
    
    movsd 24(%rsp), %xmm2           /* dF_mx */
    movsd %xmm14, %xmm3             /* theta */
    mulsd %xmm3, %xmm2              /* theta*dF_mx */
    subsd %xmm2, %xmm1              /* mx~ */
    movsd %xmm1, 64(%rsp)    /* mx~ */
    
    /* my~ = a*my0 + b*mys - theta*dF_my */
    movsd -40(%rsp), %xmm0          /* my0 */
    movsd %xmm11, %xmm1             /* a */
    mulsd %xmm0, %xmm1              /* a*my0 */
    
    movsd -8(%rsp), %xmm0           /* mys */
    movsd %xmm10, %xmm2             /* b */
    mulsd %xmm0, %xmm2              /* b*mys */
    addsd %xmm2, %xmm1              /* a*my0 + b*mys */
    
    movsd 32(%rsp), %xmm2           /* dF_my */
    movsd %xmm14, %xmm3             /* theta */
    mulsd %xmm3, %xmm2              /* theta*dF_my */
    subsd %xmm2, %xmm1              /* my~ */
    movsd %xmm1, 72(%rsp)    /* my~ */
    
    /* mz~ = a*mz0 + b*mzs - theta*dF_mz */
    movsd -32(%rsp), %xmm0          /* mz0 */
    movsd %xmm11, %xmm1             /* a */
    mulsd %xmm0, %xmm1              /* a*mz0 */
    
    movsd (%rsp), %xmm0             /* mzs */
    movsd %xmm10, %xmm2             /* b */
    mulsd %xmm0, %xmm2              /* b*mzs */
    addsd %xmm2, %xmm1              /* a*mz0 + b*mzs */
    
    movsd 40(%rsp), %xmm2           /* dF_mz */
    movsd %xmm14, %xmm3             /* theta */
    mulsd %xmm3, %xmm2              /* theta*dF_mz */
    subsd %xmm2, %xmm1              /* mz~ */
    movsd %xmm1, 8(%rsp)    /* mz~ - reuse stack */
    
    /* E~ = a*E0 + b*Es - theta*dF_E */
    movsd -24(%rsp), %xmm0          /* E0 */
    movsd %xmm11, %xmm1             /* a */
    mulsd %xmm0, %xmm1              /* a*E0 */
    
    movsd 8(%rsp), %xmm0            /* Es - wait, we just overwrote this! */
    /* Need to recalculate Es or use different location */
    /* Let me reload Es from s */
    mov $6, %rax
    imul %r8, %rax
    movsd 32(%r14, %rax, 8), %xmm0  /* qs */
    movsd 0(%r14, %rax, 8), %xmm4   /* rhos */
    movsd %xmm4, %xmm9              /* rhos */
    mulsd %xmm0, %xmm9              /* Es */
    
    movsd %xmm10, %xmm2             /* b */
    mulsd %xmm9, %xmm2              /* b*Es */
    addsd %xmm2, %xmm1              /* a*E0 + b*Es */
    
    movsd 48(%rsp), %xmm2           /* dF_E */
    movsd %xmm14, %xmm3             /* theta */
    mulsd %xmm3, %xmm2              /* theta*dF_E */
    subsd %xmm2, %xmm1              /* E~ */
    movsd %xmm1, (%rsp)     /* E~ - reuse stack */
    
    /* Now compute final values */
    movsd 56(%rsp), %xmm0   /* rho~ */
    movsd %xmm12, %xmm1     /* smalldens */
    maxsd %xmm1, %xmm0      /* rho+ = max(rho~, smalldens) */
    movsd %xmm0, 56(%rsp)   /* rho+ */
    
    /* u+ = m~ / rho+ */
    movsd 64(%rsp), %xmm1   /* mx~ */
    divsd %xmm0, %xmm1      /* vx+ */
    
    movsd 72(%rsp), %xmm2   /* my~ */
    divsd %xmm0, %xmm2      /* vy+ */
    
    movsd 8(%rsp), %xmm3    /* mz~ */
    divsd %xmm0, %xmm3      /* vz+ */
    
    /* q+ = max(smalle, E~ / rho+) */
    movsd (%rsp), %xmm4     /* E~ */
    divsd %xmm0, %xmm4      /* E~ / rho+ */
    movsd %xmm13, %xmm5     /* smalle */
    maxsd %xmm5, %xmm4      /* q+ */
    
    /* k+ = 0.5 * |u+|^2 */
    movsd %xmm1, %xmm6      /* vx+ */
    mulsd %xmm6, %xmm6      /* vx+^2 */
    movsd %xmm2, %xmm7      /* vy+ */
    mulsd %xmm7, %xmm7      /* vy+^2 */
    addsd %xmm7, %xmm6      /* vx+^2 + vy+^2 */
    movsd %xmm3, %xmm7      /* vz+ */
    mulsd %xmm7, %xmm7      /* vz+^2 */
    addsd %xmm7, %xmm6      /* |u+|^2 */
    
    /* Divide by 2.0 */
    mov $2, %rax
    cvtsi2sd %rax, %xmm7    /* xmm7 = 2.0 */
    divsd %xmm7, %xmm6      /* xmm6 = k+ = |u+|^2 / 2 */
    
    /* e+ = max(smalle, q+ - k+) */
    movsd %xmm4, %xmm8      /* q+ */
    subsd %xmm6, %xmm8      /* q+ - k+ */
    movsd %xmm13, %xmm9     /* smalle */
    maxsd %xmm9, %xmm8      /* e+ */
    
    /* Store results in s[6*i + 0..5] */
    mov $6, %rax
    imul %r8, %rax
    
    movsd 56(%rsp), %xmm0   /* rho+ */
    movsd %xmm0, 0(%r14, %rax, 8)   /* s[6i] = rho+ */
    movsd %xmm1, 8(%r14, %rax, 8)   /* s[6i+1] = vx+ */
    movsd %xmm2, 16(%r14, %rax, 8)  /* s[6i+2] = vy+ */
    movsd %xmm3, 24(%r14, %rax, 8)  /* s[6i+3] = vz+ */
    movsd %xmm4, 32(%r14, %rax, 8)  /* s[6i+4] = q+ */
    movsd %xmm8, 40(%r14, %rax, 8)  /* s[6i+5] = e+ */
    
    inc %r8
    jmp .loop_cells
    
.end:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
