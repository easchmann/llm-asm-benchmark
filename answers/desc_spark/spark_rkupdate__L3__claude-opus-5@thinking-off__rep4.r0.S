    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    /* rdi = n, rsi = s0, rdx = s, rcx = flux
       xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
       xmm5 = smalldens, xmm6 = smalle */

    testq   %rdi, %rdi
    jle     .Ldone

    /* factor = c3 * dt / dx  -> xmm7 */
    vmulsd  %xmm0, %xmm4, %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7

    /* broadcast scalars into useful forms */
    vmovsd  %xmm2, %xmm2, %xmm8      /* c1 */
    vmovsd  %xmm3, %xmm3, %xmm9      /* c2 */
    vmovsd  %xmm7, %xmm7, %xmm10     /* factor */
    vmovsd  %xmm5, %xmm5, %xmm11     /* smalldens */
    vmovsd  %xmm6, %xmm6, %xmm12     /* smalle */

    xorq    %rax, %rax               /* i = 0 */

.Lloop:
    /* offsets: s0/s cell base = 48*i, flux left face = 40*i */
    movq    %rax, %r8
    imulq   $48, %r8, %r8            /* state byte offset */
    movq    %rax, %r9
    imulq   $40, %r9, %r9            /* left flux byte offset */

    /* ---- density ---- */
    vmovsd  (%rsi,%r8), %xmm0        /* rho0 */
    vmovsd  (%rdx,%r8), %xmm1        /* rho  */
    vmulsd  %xmm8, %xmm0, %xmm13     /* c1*rho0 */
    vfmadd231sd %xmm9, %xmm1, %xmm13 /* + c2*rho  -> mass base */

    /* flux difference for mass */
    vmovsd  40(%rcx,%r9), %xmm14
    vsubsd  (%rcx,%r9), %xmm14, %xmm14
    vfnmadd231sd %xmm10, %xmm14, %xmm13   /* mass = base - factor*dflux */

    /* clamp density */
    vmaxsd  %xmm11, %xmm13, %xmm13   /* newrho */

    /* reciprocal of new density */
    vmovsd  .Lone(%rip), %xmm15
    vdivsd  %xmm13, %xmm15, %xmm15   /* 1/newrho */

    /* ---- x momentum ---- */
    vmulsd  8(%rsi,%r8), %xmm0, %xmm2    /* rho0*u0 */
    vmulsd  8(%rdx,%r8), %xmm1, %xmm3    /* rho*u */
    vmulsd  %xmm8, %xmm2, %xmm2
    vfmadd231sd %xmm9, %xmm3, %xmm2
    vmovsd  48(%rcx,%r9), %xmm14
    vsubsd  8(%rcx,%r9), %xmm14, %xmm14
    vfnmadd231sd %xmm10, %xmm14, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2         /* new u */

    /* ---- y momentum ---- */
    vmulsd  16(%rsi,%r8), %xmm0, %xmm3
    vmulsd  16(%rdx,%r8), %xmm1, %xmm4
    vmulsd  %xmm8, %xmm3, %xmm3
    vfmadd231sd %xmm9, %xmm4, %xmm3
    vmovsd  56(%rcx,%r9), %xmm14
    vsubsd  16(%rcx,%r9), %xmm14, %xmm14
    vfnmadd231sd %xmm10, %xmm14, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3         /* new v */

    /* ---- z momentum ---- */
    vmulsd  24(%rsi,%r8), %xmm0, %xmm4
    vmulsd  24(%rdx,%r8), %xmm1, %xmm5
    vmulsd  %xmm8, %xmm4, %xmm4
    vfmadd231sd %xmm9, %xmm5, %xmm4
    vmovsd  64(%rcx,%r9), %xmm14
    vsubsd  24(%rcx,%r9), %xmm14, %xmm14
    vfnmadd231sd %xmm10, %xmm14, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4         /* new w */

    /* ---- energy ---- */
    vmulsd  32(%rsi,%r8), %xmm0, %xmm0
    vmulsd  32(%rdx,%r8), %xmm1, %xmm1
    vmulsd  %xmm8, %xmm0, %xmm0
    vfmadd231sd %xmm9, %xmm1, %xmm0
    vmovsd  72(%rcx,%r9), %xmm14
    vsubsd  32(%rcx,%r9), %xmm14, %xmm14
    vfnmadd231sd %xmm10, %xmm14, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0         /* etot */
    vmaxsd  %xmm12, %xmm0, %xmm0         /* clamp etot */

    /* ---- internal energy ---- */
    vmulsd  %xmm2, %xmm2, %xmm1
    vfmadd231sd %xmm3, %xmm3, %xmm1
    vfmadd231sd %xmm4, %xmm4, %xmm1
    vmulsd  .Lhalf(%rip), %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm1
    vmaxsd  %xmm12, %xmm1, %xmm1         /* clamp eint */

    /* ---- store ---- */
    vmovsd  %xmm13, (%rdx,%r8)
    vmovsd  %xmm2,  8(%rdx,%r8)
    vmovsd  %xmm3,  16(%rdx,%r8)
    vmovsd  %xmm4,  24(%rdx,%r8)
    vmovsd  %xmm0,  32(%rdx,%r8)
    vmovsd  %xmm1,  40(%rdx,%r8)

    /* restore smalldens into xmm5 (clobbered above) */
    vmovsd  %xmm11, %xmm11, %xmm5

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
