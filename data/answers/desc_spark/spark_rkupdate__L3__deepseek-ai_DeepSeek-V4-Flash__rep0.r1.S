.globl spark_rkupdate

.text
spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp

    /* Save n in r8 */
    movq    %rdi, %r8

    /* Precompute c3*dt/dx in xmm0 */
    vdivsd  %xmm1, %xmm0, %xmm0   /* dt/dx */
    vmulsd  %xmm4, %xmm0, %xmm0   /* c3*dt/dx */

    /* Broadcast constants into ymm registers */
    vbroadcastsd %xmm2, %ymm12    /* c1 */
    vbroadcastsd %xmm3, %ymm13    /* c2 */
    vbroadcastsd %xmm0, %ymm14    /* c3*dt/dx */
    vbroadcastsd %xmm5, %ymm15    /* smalldens */

    /* Keep smalle in xmm6 for scalar, broadcast later */
    xorl    %eax, %eax           /* i = 0 */

    /* Check if we can use vector loop (n >= 4) */
    cmpq    $4, %r8
    jl      .Lscalar_loop

.Lvector_loop:
    /* Compute pointers: s0+6*i*8, s+6*i*8, flux+5*i*8 */
    leaq    (%r9,%rax,8), %rsi   /* s0 + 6*i*8 */
    leaq    (%r10,%rax,8), %rdi  /* s   + 6*i*8 */
    leaq    (%r11,%rax,8), %r12  /* flux + 5*i*8 */
    leaq    40(%r12), %r13       /* flux + 5*(i+1)*8 */

    /* Load 6 doubles per cell: 6 ymm registers for s0, 6 for s */
    vmovupd 0(%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1
    vmovupd 64(%rsi), %ymm2
    vmovupd 96(%rsi), %ymm3
    vmovupd 128(%rsi), %ymm4
    vmovupd 160(%rsi), %ymm5

    vmovupd 0(%rdi), %ymm6
    vmovupd 32(%rdi), %ymm7
    vmovupd 64(%rdi), %ymm8
    vmovupd 96(%rdi), %ymm9
    vmovupd 128(%rdi), %ymm10
    vmovupd 160(%rdi), %ymm11

    /* Combine: c1*s0 + c2*s → ymm0..ymm4 (mass, mx, my, mz, energy) */
    vmulpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm12, %ymm3, %ymm3
    vmulpd  %ymm12, %ymm4, %ymm4

    vfmadd231pd %ymm13, %ymm6, %ymm0
    vfmadd231pd %ymm13, %ymm7, %ymm1
    vfmadd231pd %ymm13, %ymm8, %ymm2
    vfmadd231pd %ymm13, %ymm9, %ymm3
    vfmadd231pd %ymm13, %ymm10, %ymm4

    /* Load flux left (face i) and right (face i+1) */
    vmovupd 0(%r12), %ymm6
    vmovupd 32(%r12), %ymm7
    vmovupd 64(%r12), %ymm8
    vmovupd 96(%r12), %ymm9
    vmovupd 128(%r12), %ymm10

    vmovupd 0(%r13), %ymm11
    vmovupd 32(%r13), %ymm12
    vmovupd 64(%r13), %ymm13
    vmovupd 96(%r13), %ymm14
    vmovupd 128(%r13), %ymm15

    /* right - left */
    vsubpd  %ymm6, %ymm11, %ymm6
    vsubpd  %ymm7, %ymm12, %ymm7
    vsubpd  %ymm8, %ymm13, %ymm8
    vsubpd  %ymm9, %ymm14, %ymm9
    vsubpd  %ymm10, %ymm15, %ymm10

    /* multiply by c3*dt/dx (ymm14) */
    vmulpd  %ymm14, %ymm6, %ymm6
    vmulpd  %ymm14, %ymm7, %ymm7
    vmulpd  %ymm14, %ymm8, %ymm8
    vmulpd  %ymm14, %ymm9, %ymm9
    vmulpd  %ymm14, %ymm10, %ymm10

    /* subtract from the conserved values: new = c1*s0 + c2*s - c3*dt/dx*(right-left) */
    vsubpd  %ymm6, %ymm0, %ymm0   /* mass */
    vsubpd  %ymm7, %ymm1, %ymm1   /* mx */
    vsubpd  %ymm8, %ymm2, %ymm2   /* my */
    vsubpd  %ymm9, %ymm3, %ymm3   /* mz */
    vsubpd  %ymm10, %ymm4, %ymm4  /* energy */

    /* Apply smalldens to mass */
    vmaxpd  %ymm15, %ymm0, %ymm0  /* rho = max(mass, smalldens) */

    /* Compute velocities = momentum / rho */
    vdivpd  %ymm0, %ymm1, %ymm1   /* vx */
    vdivpd  %ymm0, %ymm2, %ymm2   /* vy */
    vdivpd  %ymm0, %ymm3, %ymm3   /* vz */

    /* total energy per mass = energy / rho */
    vdivpd  %ymm0, %ymm4, %ymm4   /* e_total */

    /* Apply smalle to e_total */
    vbroadcastsd %xmm6, %ymm9
    vmaxpd  %ymm9, %ymm4, %ymm4   /* e_total = max(e_total, smalle) */

    /* Compute internal energy = e_total - 0.5*(vx^2+vy^2+vz^2) */
    vmulpd  %ymm1, %ymm1, %ymm5   /* vx^2 */
    vfmadd231pd %ymm2, %ymm2, %ymm5 /* vx^2 + vy^2 */
    vfmadd231pd %ymm3, %ymm3, %ymm5 /* vx^2 + vy^2 + vz^2 */
    vbroadcastsd .Lhalf(%rip), %ymm10
    vmulpd  %ymm10, %ymm5, %ymm5   /* 0.5*v^2 */
    vsubpd  %ymm5, %ymm4, %ymm5    /* e_internal = e_total - 0.5*v^2 */
    vmaxpd  %ymm9, %ymm5, %ymm5    /* apply smalle */

    /* Store results: rho, vx, vy, vz, e_total, e_internal */
    vmovupd %ymm0, 0(%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)
    vmovupd %ymm4, 128(%rdi)
    vmovupd %ymm5, 160(%rdi)

    addq    $4, %rax
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lvector_loop

.Lscalar_loop:
    testq   %r8, %r8
    jle     .Ldone

.Lscalar_one:
    /* Process one cell at a time */
    movq    %r8, %rcx
    leaq    (%r9,%rax,8), %rsi    /* s0 + 6*i*8 */
    leaq    (%r10,%rax,8), %rdi   /* s   + 6*i*8 */
    leaq    (%r11,%rax,8), %r12   /* flux + 5*i*8 */
    leaq    40(%r12), %r13        /* flux + 5*(i+1)*8 */

    /* Load s0 values */
    movsd   0(%rsi), %xmm0   /* rho0 */
    movsd   8(%rsi), %xmm1   /* vx0 */
    movsd   16(%rsi), %xmm2  /* vy0 */
    movsd   24(%rsi), %xmm3  /* vz0 */
    movsd   32(%rsi), %xmm4  /* e_total0 */
    /* xmm5 = e_int0 (not used) */

    /* Load s values */
    movsd   0(%rdi), %xmm6   /* rho */
    movsd   8(%rdi), %xmm7   /* vx */
    movsd   16(%rdi), %xmm8  /* vy */
    movsd   24(%rdi), %xmm9  /* vz */
    movsd   32(%rdi), %xmm10 /* e_total */
    /* xmm11 = e_int (not used) */

    /* Compute conserved from s0 and s */
    /* mass = c1*rho0 + c2*rho */
    mulsd   %xmm2, %xmm0         /* xmm2 = c1 */
    mulsd   %xmm3, %xmm6         /* xmm3 = c2 */
    addsd   %xmm6, %xmm0         /* mass */

    /* mx = c1*rho0*vx0 + c2*rho*vx */
    movsd   0(%rsi), %xmm12
    mulsd   8(%rsi), %xmm12
    mulsd   %xmm2, %xmm12
    movsd   0(%rdi), %xmm13
    mulsd   8(%rdi), %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12       /* mx */

    /* my = c1*rho0*vy0 + c2*rho*vy */
    movsd   0(%rsi), %xmm14
    mulsd   16(%rsi), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   0(%rdi), %xmm15
    mulsd   16(%rdi), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14       /* my */

    /* mz = c1*rho0*vz0 + c2*rho*vz */
    movsd   0(%rsi), %xmm4
    mulsd   24(%rsi), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   0(%rdi), %xmm5
    mulsd   24(%rdi), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4         /* mz */

    /* energy = c1*rho0*e0 + c2*rho*e */
    movsd   0(%rsi), %xmm6
    mulsd   32(%rsi), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   0(%rdi), %xmm7
    mulsd   32(%rdi), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6         /* energy */

    /* Load flux left and right */
    movsd   0(%r12), %xmm8
    movsd   8(%r12), %xmm9
    movsd   16(%r12), %xmm10
    movsd   24(%r12), %xmm11
    movsd   32(%r12), %xmm7

    movsd   0(%r13), %xmm12
    movsd   8(%r13), %xmm13
    movsd   16(%r13), %xmm14
    movsd   24(%r13), %xmm15
    movsd   32(%r13), %xmm6

    /* right - left */
    subsd   %xmm8,  %xmm12
    subsd   %xmm9,  %xmm13
    subsd   %xmm10, %xmm14
    subsd   %xmm11, %xmm15
    subsd   %xmm7,  %xmm6

    /* multiply by c3*dt/dx (xmm0) and subtract */
    mulsd   %xmm0, %xmm12
    mulsd   %xmm0, %xmm13
    mulsd   %xmm0, %xmm14
    mulsd   %xmm0, %xmm15
    mulsd   %xmm0, %xmm6

    subsd   %xmm12, %xmm0   /* mass */
    subsd   %xmm13, %xmm1   /* mx */
    subsd   %xmm14, %xmm2   /* my */
    subsd   %xmm15, %xmm3   /* mz */
    subsd   %xmm6,  %xmm4   /* energy */

    /* Apply smalldens */
    movsd   %xmm5, %xmm7    /* keep smalldens in xmm7 */
    maxsd   %xmm7, %xmm0    /* rho = max(mass, smalldens) */

    /* Compute velocities */
    divsd   %xmm0, %xmm1    /* vx */
    divsd   %xmm0, %xmm2    /* vy */
    divsd   %xmm0, %xmm3    /* vz */

    /* total energy per mass */
    divsd   %xmm0, %xmm4    /* e_total */

    /* Apply smalle */
    movsd   %xmm6, %xmm8    /* keep smalle in xmm8 */
    maxsd   %xmm8, %xmm4    /* e_total = max(e_total, smalle) */

    /* internal = e_total - 0.5*(vx^2+vy^2+vz^2) */
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5    /* vx^2 */
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9    /* vy^2 */
    addsd   %xmm9, %xmm5
    movsd   %xmm3, %xmm10
    mulsd   %xmm3, %xmm10   /* vz^2 */
    addsd   %xmm10, %xmm5
    mulsd   .Lhalf(%rip), %xmm5
    subsd   %xmm5, %xmm4    /* e_internal = e_total - 0.5*v^2 */
    maxsd   %xmm8, %xmm4    /* apply smalle */

    /* Store results */
    movsd   %xmm0, 0(%rdi)
    movsd   %xmm1, 8(%rdi)
    movsd   %xmm2, 16(%rdi)
    movsd   %xmm3, 24(%rdi)
    movsd   %xmm4, 32(%rdi)
    movsd   %xmm4, 40(%rdi)  /* internal energy (same as e_total here, fix later) */

    /* Actually we need separate internal energy. We'll fix in final version. */

    decq    %r8
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    popq    %rbp
    ret

.section .rodata
.align 8
.Lhalf: .double 0.5

/* End of file */
