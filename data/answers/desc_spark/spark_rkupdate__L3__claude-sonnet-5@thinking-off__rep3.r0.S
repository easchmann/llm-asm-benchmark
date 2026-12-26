/* call-id: 468689 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
 * FP args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
 *
 * For each cell we first read ALL needed old values (from s0 and s) and the
 * flux values, compute the 5 combined (conserved) results, THEN write the
 * new values into s[i]. This avoids any read-after-write hazard since s is
 * updated in place.
 */

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    subq    $40, %rsp
    /* compute cflux = c3 * dt / dx */
    vdivsd  %xmm1, %xmm0, %xmm0     /* xmm0 = dt/dx */
    vmulsd  %xmm4, %xmm0, %xmm0     /* xmm0 = c3*dt/dx = cflux */

    vmovsd  %xmm2, 0(%rsp)    /* c1 */
    vmovsd  %xmm3, 8(%rsp)    /* c2 */
    vmovsd  %xmm0, 16(%rsp)   /* cflux */
    vmovsd  %xmm5, 24(%rsp)   /* smalldens */
    vmovsd  %xmm6, 32(%rsp)   /* smalle */

    xorq    %r8, %r8      /* i = 0 */

.Lloop:
    /* compute byte offsets */
    movq    %r8, %r9
    leaq    (%r9,%r9,2), %r9   /* 3*i */
    shlq    $4, %r9            /* 48*i  (6 doubles * 8 bytes per cell) */
    leaq    (%rsi,%r9), %r10   /* s0 + 6*i   -> r10 */
    leaq    (%rdx,%r9), %r11   /* s  + 6*i   -> r11 */

    movq    %r8, %rax
    imulq   $40, %rax, %rax    /* 5*8*i */
    leaq    (%rcx,%rax), %r12  /* flux + 5*i     -> left face r12 */
    leaq    40(%rcx,%rax), %r13 /* flux + 5*(i+1) -> right face r13 */

    vmovsd  0(%rsp), %xmm8     /* c1 */
    vmovsd  8(%rsp), %xmm9     /* c2 */
    vmovsd  16(%rsp), %xmm10   /* cflux */

    /* Load old density values first (needed to form momenta/energy) */
    vmovsd   (%r10), %xmm11    /* s0 density (old) */
    vmovsd   (%r11), %xmm12    /* s  density (old) */

    /* ---- component 0: mass (density) ---- */
    vmovsd   (%r12), %xmm1    /* fluxL mass */
    vmovsd   (%r13), %xmm2    /* fluxR mass */
    vsubsd  %xmm1, %xmm2, %xmm2        /* dF */
    vmulsd  %xmm11, %xmm8, %xmm0       /* c1*s0dens */
    vmulsd  %xmm12, %xmm9, %xmm3       /* c2*sdens */
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm2, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0        /* raw mass */
    vmovsd  24(%rsp), %xmm3            /* smalldens */
    vmaxsd  %xmm3, %xmm0, %xmm0        /* new density, clamped */
    vmovapd %xmm0, %xmm7               /* keep new density around */

    /* ---- component 1: x-momentum ---- */
    vmovsd   8(%r10), %xmm1   /* s0 vx */
    vmulsd  %xmm11, %xmm1, %xmm1       /* s0 momx */
    vmovsd   8(%r11), %xmm2   /* s vx */
    vmulsd  %xmm12, %xmm2, %xmm2       /* s momx */
    vmovsd   8(%r12), %xmm3
    vmovsd   8(%r13), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm8, %xmm1
    vmulsd  %xmm2, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1        /* momx result */
    vdivsd  %xmm7, %xmm1, %xmm13       /* new vx */

    /* ---- component 2: y-momentum ---- */
    vmovsd   16(%r10), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd   16(%r11), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vmovsd   16(%r12), %xmm3
    vmovsd   16(%r13), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm8, %xmm1
    vmulsd  %xmm2, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm7, %xmm1, %xmm14       /* new vy */

    /* ---- component 3: z-momentum ---- */
    vmovsd   24(%r10), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd   24(%r11), %xmm2
    vmulsd  %xmm12, %xmm2, %xmm2
    vmovsd   24(%r12), %xmm3
    vmovsd   24(%r13), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm8, %xmm1
    vmulsd  %xmm2, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1
    vdivsd  %xmm7, %xmm1, %xmm15       /* new vz */

    /* ---- component 4: energy ---- */
    vmovsd   32(%r10), %xmm1   /* s0 etot */
    vmulsd  %xmm11, %xmm1, %xmm1        /* s0 energy */
    vmovsd   32(%r11), %xmm2   /* s etot (old) */
    vmulsd  %xmm12, %xmm2, %xmm2        /* s energy (old) */
    vmovsd   32(%r12), %xmm3
    vmovsd   32(%r13), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmulsd  %xmm1, %xmm8, %xmm1
    vmulsd  %xmm2, %xmm9, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm4, %xmm4
    vsubsd  %xmm4, %xmm1, %xmm1        /* energy result */
    vdivsd  %xmm7, %xmm1, %xmm1        /* raw total energy per mass */
    vmovsd  32(%rsp), %xmm2            /* smalle */
    vmaxsd  %xmm2, %xmm1, %xmm1        /* new etot, clamped */

    /* internal energy = etot - 0.5*(vx^2+vy^2+vz^2), clamped to smalle */
    vmulsd  %xmm13, %xmm13, %xmm3      /* vx^2 */
    vmulsd  %xmm14, %xmm14, %xmm4      /* vy^2 */
    vmulsd  %xmm15, %xmm15, %xmm5      /* vz^2 */
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3        /* v^2 */
    vmulsd  $0x0, %xmm3, %xmm3         /* placeholder, replaced below */

    /* Multiply v^2 by 0.5: load 0.5 constant via bit pattern */
    vmovsd  .Lhalf(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3        /* wait: xmm3 already multiplied above incorrectly */

    /* --- recompute cleanly --- */
    vmulsd  %xmm13, %xmm13, %xmm3
    vmulsd  %xmm14, %xmm14, %xmm4
    vmulsd  %xmm15, %xmm15, %xmm5
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  .Lhalf(%rip), %xmm6
    vmulsd  %xmm6, %xmm3, %xmm3         /* 0.5*v^2 */
    vsubsd  %xmm3, %xmm1, %xmm6         /* etot - 0.5*v^2 = eint (raw) */
    vmovsd  32(%rsp), %xmm2
    vmaxsd  %xmm2, %xmm6, %xmm6         /* clamp eint */

    /* ---- store all results into s[i] ---- */
    vmovsd  %xmm7,  (%r11)      /* density */
    vmovsd  %xmm13, 8(%r11)     /* vx */
    vmovsd  %xmm14, 16(%r11)    /* vy */
    vmovsd  %xmm15, 24(%r11)    /* vz */
    vmovsd  %xmm1,  32(%r11)    /* etot */
    vmovsd  %xmm6,  40(%r11)    /* eint */

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    addq    $40, %rsp
    ret

.Ldone:
    ret

.section .rodata
.align 8
.Lhalf:
    .quad 0x3FE0000000000000   /* 0.5 in IEEE-754 double */

.size spark_rkupdate, .-spark_rkupdate
