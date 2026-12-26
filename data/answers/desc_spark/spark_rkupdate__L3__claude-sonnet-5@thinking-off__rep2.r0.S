/* call-id: 017749 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                     double dt, double dx, double c1, double c2, double c3,
                     double smalldens, double smalle)

Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
FP args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
*/

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* compute coef = c3 * dt / dx -> store in xmm7 */
    vmulsd  %xmm0, %xmm4, %xmm7   /* c3*dt */
    vdivsd  %xmm1, %xmm7, %xmm7   /* coef = c3*dt/dx */

    /* broadcast scalar constants to xmm regs we keep live */
    vmovddup %xmm2, %xmm2         /* c1 */
    vmovddup %xmm3, %xmm3         /* c2 */
    vmovddup %xmm7, %xmm7         /* coef, dup */
    vmovddup %xmm5, %xmm8         /* smalldens */
    vmovddup %xmm6, %xmm9         /* smalle */

    xorq    %r8, %r8              /* i = 0 */

.Lloop:
    /* pointers for this cell */
    movq    %r8, %rax
    imulq   $48, %rax, %r10       /* offset in s0/s = i*6*8 = i*48 */
    leaq    (%rsi,%r10), %r11     /* s0 + i*6 */
    leaq    (%rdx,%r10), %r12     /* s  + i*6 */

    movq    %r8, %rax
    imulq   $40, %rax, %r13       /* offset in flux = i*5*8 = i*40 */
    leaq    (%rcx,%r13), %r14     /* flux + i*5  -> left face */
    leaq    40(%r14), %r15        /* flux + (i+1)*5 -> right face */

    /* Load s0 values: density, vx, vy, vz, etot at [r11..r11+32] (5 doubles) */
    vmovupd (%r11), %ymm0         /* s0: dens, vx, vy, vz */
    vmovsd  32(%r11), %xmm10      /* s0: etot */

    /* Load s values similarly */
    vmovupd (%r12), %ymm1         /* s: dens, vx, vy, vz */
    vmovsd  32(%r12), %xmm11      /* s: etot */

    /* convert s0 to conserved: dens, dens*vx, dens*vy, dens*vz */
    vpermpd $0x00, %ymm0, %ymm4   /* broadcast dens (lane0) to all lanes */
    vmulpd  %ymm4, %ymm0, %ymm12  /* ymm12 = [d*d, d*vx, d*vy, d*vz] - wrong for lane0 */
    /* fix lane0: should be just dens, not dens*dens. Build manually instead. */

    /* Simpler approach: extract scalars and build conserved via scalar ops for correctness */
    vmovsd  (%r11), %xmm13        /* s0 dens */
    vmovsd  8(%r11), %xmm14       /* s0 vx */
    vmovsd  16(%r11), %xmm15      /* s0 vy */
    vextractf128 $1, %ymm0, %xmm0 /* top half of ymm0: [vz, (garbage/next)] */
    vmovsd  %xmm0, %xmm0, %xmm0   /* vz in low of xmm0 */

    /* conserved s0: cd0=dens, cmx0=dens*vx, cmy0=dens*vy, cmz0=dens*vz, ce0=dens*etot */
    vmulsd  %xmm13, %xmm14, %xmm14   /* cmx0 */
    vmulsd  %xmm13, %xmm15, %xmm15   /* cmy0 */
    vmulsd  %xmm13, %xmm0, %xmm0     /* cmz0 */
    vmulsd  %xmm13, %xmm10, %xmm10   /* ce0 */
    /* xmm13 = cd0 (dens) already */

    /* conserved s: */
    vmovsd  (%r12), %xmm1          /* s dens */
    vmovsd  8(%r12), %xmm2b
    .equ xmm2b_unused, 0
    jmp .Lcontinue_fixed

.Lcontinue_fixed:
    vmovsd  8(%r12), %xmm4         /* s vx */
    vmovsd  16(%r12), %xmm5        /* s vy */
    vmovsd  24(%r12), %xmm6        /* s vz */

    vmulsd  %xmm1, %xmm4, %xmm4    /* cmx = d*vx */
    vmulsd  %xmm1, %xmm5, %xmm5    /* cmy = d*vy */
    vmulsd  %xmm1, %xmm6, %xmm6    /* cmz = d*vz */
    vmulsd  %xmm1, %xmm11, %xmm11  /* ce  = d*etot */
    /* xmm1 = cd (s dens) */

    /* Now combine: val = c1*s0val + c2*sval - coef*(fluxR - fluxL) */
    /* c1,c2,coef currently stored duplicated in xmm2,xmm3,xmm7 (ymm regs, low128 used) */
    vmovsd  %xmm2, %xmm20, %xmm20  /* placeholder not used */

    /* density component */
    vmovsd  (%r14), %xmm21         /* fluxL mass */
    vmovsd  (%r15), %xmm22         /* fluxR mass */
    vsubsd  %xmm21, %xmm22, %xmm22 /* fluxR - fluxL */
    vmulsd  %xmm7, %xmm22, %xmm22  /* coef * diff */
    vmulsd  %xmm2, %xmm13, %xmm23  /* c1*cd0 */
    vmulsd  %xmm3, %xmm1, %xmm24   /* c2*cd */
    vaddsd  %xmm23, %xmm24, %xmm24
    vsubsd  %xmm22, %xmm24, %xmm24 /* newdens (pre-clamp) */
    vmaxsd  %xmm8, %xmm24, %xmm24  /* clamp to smalldens */
    vmovsd  %xmm24, 0(%r12)        /* store density */

    /* x-momentum -> velocity */
    vmovsd  8(%r14), %xmm21
    vmovsd  8(%r15), %xmm22
    vsubsd  %xmm21, %xmm22, %xmm22
    vmulsd  %xmm7, %xmm22, %xmm22
    vmulsd  %xmm2, %xmm14, %xmm23
    vmulsd  %xmm3, %xmm4, %xmm25
    vaddsd  %xmm23, %xmm25, %xmm25
    vsubsd  %xmm22, %xmm25, %xmm25  /* new momentum x */
    vdivsd  %xmm24, %xmm25, %xmm25  /* new vx */
    vmovsd  %xmm25, 8(%r12)
    vmulsd  %xmm25, %xmm25, %xmm30  /* vx^2 */

    /* y-momentum -> velocity */
    vmovsd  16(%r14), %xmm21
    vmovsd  16(%r15), %xmm22
    vsubsd  %xmm21, %xmm22, %xmm22
    vmulsd  %xmm7, %xmm22, %xmm22
    vmulsd  %xmm2, %xmm15, %xmm23
    vmulsd  %xmm3, %xmm5, %xmm26
    vaddsd  %xmm23, %xmm26, %xmm26
    vsubsd  %xmm22, %xmm26, %xmm26
    vdivsd  %xmm24, %xmm26, %xmm26  /* new vy */
    vmovsd  %xmm26, 16(%r12)
    vmulsd  %xmm26, %xmm26, %xmm31
    vaddsd  %xmm30, %xmm31, %xmm30  /* vx^2+vy^2 */

    /* z-momentum -> velocity */
    vmovsd  24(%r14), %xmm21
    vmovsd  24(%r15), %xmm22
    vsubsd  %xmm21, %xmm22, %xmm22
    vmulsd  %xmm7, %xmm22, %xmm22
    vmulsd  %xmm2, %xmm0, %xmm23
    vmulsd  %xmm3, %xmm6, %xmm27
    vaddsd  %xmm23, %xmm27, %xmm27
    vsubsd  %xmm22, %xmm27, %xmm27
    vdivsd  %xmm24, %xmm27, %xmm27  /* new vz */
    vmovsd  %xmm27, 24(%r12)
    vmulsd  %xmm27, %xmm27, %xmm31
    vaddsd  %xmm30, %xmm31, %xmm30  /* vx^2+vy^2+vz^2 */

    /* energy */
    vmovsd  32(%r14), %xmm21
    vmovsd  32(%r15), %xmm22
    vsubsd  %xmm21, %xmm22, %xmm22
    vmulsd  %xmm7, %xmm22, %xmm22
    vmulsd  %xmm2, %xmm10, %xmm23
    vmulsd  %xmm3, %xmm11, %xmm28
    vaddsd  %xmm23, %xmm28, %xmm28
    vsubsd  %xmm22, %xmm28, %xmm28  /* new energy (conserved) */
    vdivsd  %xmm24, %xmm28, %xmm28  /* new etot = e/newdens */
    vmaxsd  %xmm9, %xmm28, %xmm28   /* clamp smalle */
    vmovsd  %xmm28, 32(%r12)

    /* internal energy = etot - 0.5*speed2, clamp smalle */
    vmulsd  .Lhalf(%rip), %xmm30, %xmm30
    vsubsd  %xmm30, %xmm28, %xmm29
    vmaxsd  %xmm9, %xmm29, %xmm29
    vmovsd  %xmm29, 40(%r12)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5

.size spark_rkupdate, .-spark_rkupdate
