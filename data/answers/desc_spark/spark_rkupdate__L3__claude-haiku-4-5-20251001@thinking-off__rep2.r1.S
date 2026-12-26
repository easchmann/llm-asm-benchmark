.text
.globl spark_rkupdate

/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                       double dt, double dx, double c1, double c2, double c3,
                       double smalldens, double smalle)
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
    /* Preserve callee-saved registers on stack with proper alignment */
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp          /* Allocate space for local variables */
    
    /* Save XMM and other values */
    movsd %xmm0, -8(%rbp)   /* dt */
    movsd %xmm1, -16(%rbp)  /* dx */
    movsd %xmm2, -24(%rbp)  /* c1 */
    movsd %xmm3, -32(%rbp)  /* c2 */
    movsd %xmm4, -40(%rbp)  /* c3 */
    movsd %xmm5, -48(%rbp)  /* smalldens */
    movsd %xmm6, -56(%rbp)  /* smalle */
    
    /* Compute dt/dx */
    movsd -8(%rbp), %xmm7
    movsd -16(%rbp), %xmm8
    divsd %xmm8, %xmm7     /* xmm7 = dt/dx */
    
    /* Compute c3*dt/dx */
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8     /* xmm8 = c3*dt/dx */
    movsd %xmm8, -64(%rbp)  /* Save c3*dt/dx */
    
    xor %rax, %rax         /* rax = cell index i */
    
.loop_cells:
    cmp %rdi, %rax
    jge .done
    
    /* Compute offsets */
    mov %rax, %r8
    imul $6, %r8            /* r8 = 6*i (cell offset in s0/s) */
    mov %rax, %r9
    imul $5, %r9            /* r9 = 5*i (face i offset in flux) */
    
    /* Load s0 values */
    movsd (%rsi,%r8,8), %xmm0       /* rho0 */
    movsd 8(%rsi,%r8,8), %xmm1      /* vx0 */
    movsd 16(%rsi,%r8,8), %xmm2     /* vy0 */
    movsd 24(%rsi,%r8,8), %xmm3     /* vz0 */
    movsd 32(%rsi,%r8,8), %xmm4     /* e0 */
    
    /* Load s values */
    movsd (%rdx,%r8,8), %xmm5       /* rho */
    movsd 8(%rdx,%r8,8), %xmm6      /* vx */
    movsd 16(%rdx,%r8,8), %xmm7     /* vy */
    movsd 24(%rdx,%r8,8), %xmm8     /* vz */
    movsd 32(%rdx,%r8,8), %xmm9     /* etot */
    
    /* Build conserved values from s0 */
    /* mass0 = rho0 */
    movsd %xmm0, -72(%rbp)
    
    /* px0 = rho0 * vx0 */
    movsd %xmm1, %xmm10
    mulsd %xmm0, %xmm10
    movsd %xmm10, -80(%rbp)
    
    /* py0 = rho0 * vy0 */
    movsd %xmm2, %xmm10
    mulsd %xmm0, %xmm10
    movsd %xmm10, -88(%rbp)
    
    /* pz0 = rho0 * vz0 */
    movsd %xmm3, %xmm10
    mulsd %xmm0, %xmm10
    movsd %xmm10, -96(%rbp)
    
    /* E0 = rho0 * e0 */
    movsd %xmm4, %xmm10
    mulsd %xmm0, %xmm10
    movsd %xmm10, -104(%rbp)
    
    /* Build conserved values from s */
    /* mass = rho */
    movsd %xmm5, -112(%rbp)
    
    /* px = rho * vx */
    movsd %xmm6, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -120(%rbp)
    
    /* py = rho * vy */
    movsd %xmm7, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -128(%rbp)
    
    /* pz = rho * vz */
    movsd %xmm8, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -136(%rbp)
    
    /* E = rho * etot */
    movsd %xmm9, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm10, -144(%rbp)
    
    /* Load flux through left face (face i) */
    movsd (%rcx,%r9,8), %xmm0       /* flux_left_mass */
    movsd 8(%rcx,%r9,8), %xmm1      /* flux_left_px */
    movsd 16(%rcx,%r9,8), %xmm2     /* flux_left_py */
    movsd 24(%rcx,%r9,8), %xmm3     /* flux_left_pz */
    movsd 32(%rcx,%r9,8), %xmm4     /* flux_left_E */
    
    /* Load flux through right face (face i+1) */
    mov %rax, %r10
    add $1, %r10
    imul $5, %r10           /* r10 = 5*(i+1) */
    
    movsd (%rcx,%r10,8), %xmm5      /* flux_right_mass */
    movsd 8(%rcx,%r10,8), %xmm6     /* flux_right_px */
    movsd 16(%rcx,%r10,8), %xmm7    /* flux_right_py */
    movsd 24(%rcx,%r10,8), %xmm8    /* flux_right_pz */
    movsd 32(%rcx,%r10,8), %xmm9    /* flux_right_E */
    
    /* Update mass: c1*mass0 + c2*mass - c3*dt/dx*(flux_right_mass - flux_left_mass) */
    movsd -72(%rbp), %xmm10         /* mass0 */
    movsd -24(%rbp), %xmm11         /* c1 */
    mulsd %xmm11, %xmm10            /* c1*mass0 */
    
    movsd -112(%rbp), %xmm11        /* mass */
    movsd -32(%rbp), %xmm12         /* c2 */
    mulsd %xmm12, %xmm11            /* c2*mass */
    
    addsd %xmm11, %xmm10            /* c1*mass0 + c2*mass */
    
    subsd %xmm0, %xmm5              /* flux_net_mass = right - left */
    movsd -64(%rbp), %xmm11         /* c3*dt/dx */
    mulsd %xmm11, %xmm5             /* c3*dt/dx*flux_net_mass */
    
    subsd %xmm5, %xmm10             /* new_mass_conserved */
    
    /* Clamp mass to smalldens */
    movsd -48(%rbp), %xmm11         /* smalldens */
    maxsd %xmm11, %xmm10            /* new_density */
    movsd %xmm10, -152(%rbp)        /* save new_density */
    
    /* Update px */
    movsd -80(%rbp), %xmm10         /* px0 */
    movsd -24(%rbp), %xmm11         /* c1 */
    mulsd %xmm11, %xmm10            /* c1*px0 */
    
    movsd -120(%rbp), %xmm11        /* px */
    movsd -32(%rbp), %xmm12         /* c2 */
    mulsd %xmm12, %xmm11            /* c2*px */
    
    addsd %xmm11, %xmm10            /* c1*px0 + c2*px */
    
    subsd %xmm1, %xmm6              /* flux_net_px */
    movsd -64(%rbp), %xmm11         /* c3*dt/dx */
    mulsd %xmm11, %xmm6             /* c3*dt/dx*flux_net_px */
    
    subsd %xmm6, %xmm10             /* new_px_conserved */
    
    /* Compute new_vx */
    movsd %xmm10, %xmm11
    movsd -152(%rbp), %xmm12        /* new_density */
    divsd %xmm12, %xmm11            /* new_vx */
    movsd %xmm11, -160(%rbp)        /* save new_vx */
    
    /* Update py */
    movsd -88(%rbp), %xmm10         /* py0 */
    movsd -24(%rbp), %xmm11         /* c1 */
    mulsd %xmm11, %xmm10            /* c1*py0 */
    
    movsd -128(%rbp), %xmm11        /* py */
    movsd -32(%rbp), %xmm12         /* c2 */
    mulsd %xmm12, %xmm11            /* c2*py */
    
    addsd %xmm11, %xmm10            /* c1*py0 + c2*py */
    
    subsd %xmm2, %xmm7              /* flux_net_py */
    movsd -64(%rbp), %xmm11         /* c3*dt/dx */
    mulsd %xmm11, %xmm7             /* c3*dt/dx*flux_net_py */
    
    subsd %xmm7, %xmm10             /* new_py_conserved */
    
    /* Compute new_vy */
    movsd %xmm10, %xmm11
    movsd -152(%rbp), %xmm12        /* new_density */
    divsd %xmm12, %xmm11            /* new_vy */
    movsd %xmm11, -168(%rbp)        /* save new_vy */
    
    /* Update pz */
    movsd -96(%rbp), %xmm10         /* pz0 */
    movsd -24(%rbp), %xmm11         /* c1 */
    mulsd %xmm11, %xmm10            /* c1*pz0 */
    
    movsd -136(%rbp), %xmm11        /* pz */
    movsd -32(%rbp), %xmm12         /* c2 */
    mulsd %xmm12, %xmm11            /* c2*pz */
    
    addsd %xmm11, %xmm10            /* c1*pz0 + c2*pz */
    
    subsd %xmm3, %xmm8              /* flux_net_pz */
    movsd -64(%rbp), %xmm11         /* c3*dt/dx */
    mulsd %xmm11, %xmm8             /* c3*dt/dx*flux_net_pz */
    
    subsd %xmm8, %xmm10             /* new_pz_conserved */
    
    /* Compute new_vz */
    movsd %xmm10, %xmm11
    movsd -152(%rbp), %xmm12        /* new_density */
    divsd %xmm12, %xmm11            /* new_vz */
    movsd %xmm11, -176(%rbp)        /* save new_vz */
    
    /* Update E */
    movsd -104(%rbp), %xmm10        /* E0 */
    movsd -24(%rbp), %xmm11         /* c1 */
    mulsd %xmm11, %xmm10            /* c1*E0 */
    
    movsd -144(%rbp), %xmm11        /* E */
    movsd -32(%rbp), %xmm12         /* c2 */
    mulsd %xmm12, %xmm11            /* c2*E */
    
    addsd %xmm11, %xmm10            /* c1*E0 + c2*E */
    
    subsd %xmm4, %xmm9              /* flux_net_E */
    movsd -64(%rbp), %xmm11         /* c3*dt/dx */
    mulsd %xmm11, %xmm9             /* c3*dt/dx*flux_net_E */
    
    subsd %xmm9, %xmm10             /* new_E_conserved */
    
    /* Compute new_etot */
    movsd %xmm10, %xmm11
    movsd -152(%rbp), %xmm12        /* new_density */
    divsd %xmm12, %xmm11            /* new_etot */
    movsd -56(%rbp), %xmm12         /* smalle */
    maxsd %xmm12, %xmm11            /* clamp to smalle */
    movsd %xmm11, -184(%rbp)        /* save new_etot */
    
    /* Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd -160(%rbp), %xmm10        /* new_vx */
    mulsd %xmm10, %xmm10            /* vx^2 */
    
    movsd -168(%rbp), %xmm11        /* new_vy */
    mulsd %xmm11, %xmm11            /* vy^2 */
    addsd %xmm11, %xmm10            /* vx^2 + vy^2 */
    
    movsd -176(%rbp), %xmm11        /* new_vz */
    mulsd %xmm11, %xmm11            /* vz^2 */
    addsd %xmm11, %xmm10            /* vx^2 + vy^2 + vz^2 */
    
    movsd .const_half(%rip), %xmm11
    mulsd %xmm11, %xmm10            /* 0.5 * (vx^2 + vy^2 + vz^2) */
    
    /* Compute internal energy: etot - kinetic */
    movsd -184(%rbp), %xmm11        /* new_etot */
    subsd %xmm10, %xmm11            /* new_ie = new_etot - kinetic */
    
    /* Clamp internal energy to smalle */
    movsd -56(%rbp), %xmm12         /* smalle */
    maxsd %xmm12, %xmm11            /* clamp to smalle */
    movsd %xmm11, -192(%rbp)        /* save new_ie */
    
    /* Store results in s[6*i+...] */
    movsd -152(%rbp), %xmm0         /* new_density */
    movsd %xmm0, (%rdx,%r8,8)
    
    movsd -160(%rbp), %xmm0         /* new_vx */
    movsd %xmm0, 8(%rdx,%r8,8)
    
    movsd -168(%rbp), %xmm0         /* new_vy */
    movsd %xmm0, 16(%rdx,%r8,8)
    
    movsd -176(%rbp), %xmm0         /* new_vz */
    movsd %xmm0, 24(%rdx,%r8,8)
    
    movsd -184(%rbp), %xmm0         /* new_etot */
    movsd %xmm0, 32(%rdx,%r8,8)
    
    movsd -192(%rbp), %xmm0         /* new_ie */
    movsd %xmm0, 40(%rdx,%r8,8)
    
    /* Next cell */
    inc %rax
    jmp .loop_cells
    
.done:
    add $160, %rsp
    pop %rbp
    ret

.section .data
.const_half:
    .double 0.5
