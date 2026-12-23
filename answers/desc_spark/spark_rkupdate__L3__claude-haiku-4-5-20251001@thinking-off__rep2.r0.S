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
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments and compute dt/dx */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = s0 */
    mov %rdx, %r14        /* r14 = s */
    mov %rcx, %r15        /* r15 = flux */
    
    movsd %xmm0, -8(%rbp)   /* stack: dt */
    movsd %xmm1, -16(%rbp)  /* stack: dx */
    movsd %xmm2, -24(%rbp)  /* stack: c1 */
    movsd %xmm3, -32(%rbp)  /* stack: c2 */
    movsd %xmm4, -40(%rbp)  /* stack: c3 */
    movsd %xmm5, -48(%rbp)  /* stack: smalldens */
    movsd %xmm6, -56(%rbp)  /* stack: smalle */
    
    /* Compute dt/dx in xmm7 */
    movsd -8(%rbp), %xmm7
    movsd -16(%rbp), %xmm0
    divsd %xmm0, %xmm7     /* xmm7 = dt/dx */
    
    /* Compute c3*dt/dx in xmm8 */
    movsd -40(%rbp), %xmm8
    mulsd %xmm7, %xmm8     /* xmm8 = c3*dt/dx */
    
    xor %rbx, %rbx         /* rbx = cell index i */
    
.loop_cells:
    cmp %r12, %rbx
    jge .done
    
    /* Compute offsets */
    mov %rbx, %rax
    imul $6, %rax, %r8     /* r8 = 6*i (cell offset in s0/s) */
    mov %rbx, %rax
    imul $5, %rax, %r9     /* r9 = 5*i (face i offset in flux) */
    
    /* Load s0 values: rho0, vx0, vy0, vz0, e0, ie0 */
    movsd (%r13,%r8,8), %xmm0       /* rho0 */
    movsd 8(%r13,%r8,8), %xmm1      /* vx0 */
    movsd 16(%r13,%r8,8), %xmm2     /* vy0 */
    movsd 24(%r13,%r8,8), %xmm3     /* vz0 */
    movsd 32(%r13,%r8,8), %xmm4     /* e0 */
    
    /* Load s values: rho, vx, vy, vz, etot, ie */
    movsd (%r14,%r8,8), %xmm9       /* rho */
    movsd 8(%r14,%r8,8), %xmm10     /* vx */
    movsd 16(%r14,%r8,8), %xmm11    /* vy */
    movsd 24(%r14,%r8,8), %xmm12    /* vz */
    movsd 32(%r14,%r8,8), %xmm13    /* etot */
    
    /* Load flux through left face (face i): flux[5*i+v] */
    movsd (%r15,%r9,8), %xmm14      /* flux_left: mass */
    movsd 8(%r15,%r9,8), %xmm15     /* flux_left: x-momentum */
    
    /* Compute conserved values from s0 */
    mulsd %xmm0, %xmm0   /* rho0*rho0 (temp, will compute mass) */
    movsd (%r13,%r8,8), %xmm0       /* reload rho0 */
    
    /* Build conserved state from s0: mass, momenta, energy */
    movsd %xmm0, -64(%rbp)  /* mass0 = rho0 */
    movsd %xmm1, %xmm5      /* vx0 */
    mulsd %xmm0, %xmm5      /* px0 = rho0*vx0 */
    movsd %xmm5, -72(%rbp)  /* px0 */
    
    movsd %xmm2, %xmm5      /* vy0 */
    mulsd %xmm0, %xmm5      /* py0 = rho0*vy0 */
    movsd %xmm5, -80(%rbp)  /* py0 */
    
    movsd %xmm3, %xmm5      /* vz0 */
    mulsd %xmm0, %xmm5      /* pz0 = rho0*vz0 */
    movsd %xmm5, -88(%rbp)  /* pz0 */
    
    movsd %xmm4, %xmm5      /* e0 */
    mulsd %xmm0, %xmm5      /* E0 = rho0*e0 */
    movsd %xmm5, -96(%rbp)  /* E0 */
    
    /* Build conserved state from s: mass, momenta, energy */
    movsd %xmm9, -104(%rbp) /* mass = rho */
    movsd %xmm10, %xmm5     /* vx */
    mulsd %xmm9, %xmm5      /* px = rho*vx */
    movsd %xmm5, -112(%rbp) /* px */
    
    movsd %xmm11, %xmm5     /* vy */
    mulsd %xmm9, %xmm5      /* py = rho*vy */
    movsd %xmm5, -120(%rbp) /* py */
    
    movsd %xmm12, %xmm5     /* vz */
    mulsd %xmm9, %xmm5      /* pz = rho*vz */
    movsd %xmm5, -128(%rbp) /* pz */
    
    movsd %xmm13, %xmm5     /* etot */
    mulsd %xmm9, %xmm5      /* E = rho*etot */
    movsd %xmm5, -136(%rbp) /* E */
    
    /* Load flux through right face (face i+1): flux[5*(i+1)+v] */
    mov %rbx, %rax
    add $1, %rax
    imul $5, %rax, %rax
    movsd (%r15,%rax,8), %xmm5      /* flux_right: mass */
    movsd 8(%r15,%rax,8), %xmm6     /* flux_right: x-momentum */
    movsd 16(%r15,%rax,8), %xmm7    /* flux_right: y-momentum */
    movsd 24(%r15,%rax,8), %xmm0    /* flux_right: z-momentum */
    movsd 32(%r15,%rax,8), %xmm1    /* flux_right: energy */
    
    /* Compute net flux (right - left) and apply update */
    movsd -24(%rbp), %xmm2  /* c1 */
    movsd -32(%rbp), %xmm3  /* c2 */
    movsd -40(%rbp), %xmm4  /* c3 (note: already multiplied by dt/dx = c3*dt/dx in xmm8) */
    
    /* Update mass */
    movsd -64(%rbp), %xmm9  /* mass0 */
    mulsd %xmm2, %xmm9      /* c1*mass0 */
    movsd -104(%rbp), %xmm10 /* mass */
    mulsd %xmm3, %xmm10     /* c2*mass */
    addsd %xmm10, %xmm9     /* c1*mass0 + c2*mass */
    
    /* flux_net_mass = flux_right_mass - flux_left_mass */
    subsd %xmm14, %xmm5     /* flux_net_mass */
    mulsd %xmm8, %xmm5      /* c3*dt/dx * flux_net_mass */
    subsd %xmm5, %xmm9      /* new_mass_conserved */
    
    /* Clamp mass to smalldens */
    movsd -48(%rbp), %xmm10 /* smalldens */
    maxsd %xmm10, %xmm9     /* new_density = max(new_mass, smalldens) */
    movsd %xmm9, -144(%rbp) /* save new_density */
    
    /* Update momentum components */
    /* px update */
    movsd -72(%rbp), %xmm10 /* px0 */
    mulsd %xmm2, %xmm10     /* c1*px0 */
    movsd -112(%rbp), %xmm11 /* px */
    mulsd %xmm3, %xmm11     /* c2*px */
    addsd %xmm11, %xmm10    /* c1*px0 + c2*px */
    
    subsd %xmm15, %xmm6     /* flux_net_px = flux_right - flux_left */
    mulsd %xmm8, %xmm6      /* c3*dt/dx * flux_net_px */
    subsd %xmm6, %xmm10     /* new_px_conserved */
    
    /* Compute new_vx = new_px / new_density */
    movsd %xmm9, %xmm11     /* new_density */
    movsd %xmm10, %xmm12    /* new_px */
    divsd %xmm11, %xmm12    /* new_vx */
    movsd %xmm12, -152(%rbp) /* save new_vx */
    
    /* py update */
    movsd -80(%rbp), %xmm10 /* py0 */
    mulsd %xmm2, %xmm10     /* c1*py0 */
    movsd -120(%rbp), %xmm11 /* py */
    mulsd %xmm3, %xmm11     /* c2*py */
    addsd %xmm11, %xmm10    /* c1*py0 + c2*py */
    
    subsd (%r15,%r9,8), %xmm7  /* Load and subtract flux_left_py */
    mov %rbx, %rax
    add $1, %rax
    imul $5, %rax, %rax
    movsd 16(%r15,%rax,8), %xmm7   /* flux_right_py (already computed above) */
    movsd 16(%r15,%r9,8), %xmm11   /* flux_left_py */
    subsd %xmm11, %xmm7     /* flux_net_py */
    mulsd %xmm8, %xmm7      /* c3*dt/dx * flux_net_py */
    subsd %xmm7, %xmm10     /* new_py_conserved */
    
    /* Compute new_vy = new_py / new_density */
    movsd %xmm9, %xmm11     /* new_density */
    movsd %xmm10, %xmm12    /* new_py */
    divsd %xmm11, %xmm12    /* new_vy */
    movsd %xmm12, -160(%rbp) /* save new_vy */
    
    /* pz update */
    movsd -88(%rbp), %xmm10 /* pz0 */
    mulsd %xmm2, %xmm10     /* c1*pz0 */
    movsd -128(%rbp), %xmm11 /* pz */
    mulsd %xmm3, %xmm11     /* c2*pz */
    addsd %xmm11, %xmm10    /* c1*pz0 + c2*pz */
    
    /* flux_left_pz and flux_right_pz already loaded above */
    mov %rbx, %rax
    add $1, %rax
    imul $5, %rax, %rax
    movsd 24(%r15,%rax,8), %xmm7   /* flux_right_pz (already in xmm0 above) */
    movsd 24(%r15,%r9,8), %xmm11   /* flux_left_pz (loaded as xmm0 above) */
    subsd %xmm11, %xmm7     /* flux_net_pz */
    mulsd %xmm8, %xmm7      /* c3*dt/dx * flux_net_pz */
    subsd %xmm7, %xmm10     /* new_pz_conserved */
    
    /* Compute new_vz = new_pz / new_density */
    movsd %xmm9, %xmm11     /* new_density */
    movsd %xmm10, %xmm12    /* new_pz */
    divsd %xmm11, %xmm12    /* new_vz */
    movsd %xmm12, -168(%rbp) /* save new_vz */
    
    /* E (energy) update */
    movsd -96(%rbp), %xmm10 /* E0 */
    mulsd %xmm2, %xmm10     /* c1*E0 */
    movsd -136(%rbp), %xmm11 /* E */
    mulsd %xmm3, %xmm11     /* c2*E */
    addsd %xmm11, %xmm10    /* c1*E0 + c2*E */
    
    /* flux_left_E and flux_right_E */
    movsd 32(%r15,%r9,8), %xmm11   /* flux_left_E */
    mov %rbx, %rax
    add $1, %rax
    imul $5, %rax, %rax
    movsd 32(%r15,%rax,8), %xmm7   /* flux_right_E */
    subsd %xmm11, %xmm7     /* flux_net_E */
    mulsd %xmm8, %xmm7      /* c3*dt/dx * flux_net_E */
    subsd %xmm7, %xmm10     /* new_E_conserved */
    
    /* Compute new_etot = new_E / new_density, clamp to smalle */
    movsd %xmm9, %xmm11     /* new_density */
    movsd %xmm10, %xmm12    /* new_E */
    divsd %xmm11, %xmm12    /* new_etot */
    movsd -56(%rbp), %xmm13 /* smalle */
    maxsd %xmm13, %xmm12    /* clamp to smalle */
    movsd %xmm12, -176(%rbp) /* save new_etot */
    
    /* Compute kinetic energy: 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd -152(%rbp), %xmm10 /* new_vx */
    mulsd %xmm10, %xmm10    /* vx^2 */
    movsd -160(%rbp), %xmm11 /* new_vy */
    mulsd %xmm11, %xmm11    /* vy^2 */
    addsd %xmm11, %xmm10    /* vx^2 + vy^2 */
    movsd -168(%rbp), %xmm11 /* new_vz */
    mulsd %xmm11, %xmm11    /* vz^2 */
    addsd %xmm11, %xmm10    /* vx^2 + vy^2 + vz^2 */
    movsd .const_half(%rip), %xmm11
    mulsd %xmm11, %xmm10    /* 0.5 * (vx^2 + vy^2 + vz^2) */
    
    /* Compute internal energy: etot - kinetic */
    movsd -176(%rbp), %xmm11 /* new_etot */
    subsd %xmm10, %xmm11    /* new_ie = new_etot - kinetic */
    
    /* Clamp internal energy to smalle */
    movsd -56(%rbp), %xmm12 /* smalle */
    maxsd %xmm12, %xmm11    /* clamp to smalle */
    
    /* Store results in s[6*i+...] */
    movsd -144(%rbp), %xmm0 /* new_density */
    movsd %xmm0, (%r14,%r8,8)
    
    movsd -152(%rbp), %xmm0 /* new_vx */
    movsd %xmm0, 8(%r14,%r8,8)
    
    movsd -160(%rbp), %xmm0 /* new_vy */
    movsd %xmm0, 16(%r14,%r8,8)
    
    movsd -168(%rbp), %xmm0 /* new_vz */
    movsd %xmm0, 24(%r14,%r8,8)
    
    movsd -176(%rbp), %xmm0 /* new_etot */
    movsd %xmm0, 32(%r14,%r8,8)
    
    movsd %xmm11, 40(%r14,%r8,8)    /* new_ie */
    
    /* Next cell */
    inc %rbx
    jmp .loop_cells
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.const_half:
    .double 0.5
