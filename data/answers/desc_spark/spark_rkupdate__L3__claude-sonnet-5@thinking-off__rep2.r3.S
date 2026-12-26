/* call-id: 529179 */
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

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmulsd  %xmm0, %xmm4, %xmm0   /* c3*dt */
    vdivsd  %xmm1, %xmm0, %xmm0   /* coef = c3*dt/dx */

    subq    $40, %rsp
    vmovsd  %xmm0, 0(%rsp)        /* coef */
    vmovsd  %xmm2, 8(%rsp)        /* c1 */
    vmovsd  %xmm3, 16(%rsp)       /* c2 */
    vmovsd  %xmm5, 24(%rsp)       /* smalldens */
    vmovsd  %xmm6, 32(%rsp)       /* smalle */

    xorq    %r8, %r8

.Lloop:
    movq    %r8, %rax
    imulq   $48, %rax, %r10
    leaq    (%rsi,%r10), %r11     /* s0 + i*6 */
    leaq    (%rdx,%r10), %r12     /* s  + i*6 */

    movq    %r8, %rax
    imulq   $40, %rax, %r13
    leaq    (%rcx,%r13), %r14     /* flux left face */
    leaq    40(%r14), %r15        /* flux right face */

    /* load constants fresh each iter */
    vmovsd  0(%rsp), %xmm7         /* coef */
    vmovsd  8(%rsp), %xmm2         /* c1 */
    vmovsd  16(%rsp), %xmm3        /* c2 */

    /* s0: dens(xmm13), vx0(xmm14), vy0(xmm15), vz0(xmm11), etot0(xmm12) */
    vmovsd  (%r11), %xmm13
    vmovsd  8(%r11), %xmm14
    vmovsd  16(%r11), %xmm15
    vmovsd  24(%r11), %xmm11
    vmovsd  32(%r11), %xmm12

    vmulsd  %xmm13, %xmm14, %xmm14   /* cmx0 */
    vmulsd  %xmm13, %xmm15, %xmm15   /* cmy0 */
    vmulsd  %xmm13, %xmm11, %xmm11   /* cmz0 */
    vmulsd  %xmm13, %xmm12, %xmm12   /* ce0 */
    /* xmm13 = cd0 */

    /* s: dens(xmm1), vx(xmm4), vy(xmm5), vz(xmm6), etot(xmm9) */
    vmovsd  (%r12), %xmm1
    vmovsd  8(%r12), %xmm4
    vmovsd  16(%r12), %xmm5
    vmovsd  24(%r12), %xmm6
    vmovsd  32(%r12), %xmm9

    vmulsd  %xmm1, %xmm4, %xmm4    /* cmx */
    vmulsd  %xmm1, %xmm5, %xmm5    /* cmy */
    vmulsd  %xmm1, %xmm6, %xmm6    /* cmz */
    vmulsd  %xmm1, %xmm9, %xmm9    /* ce */
    /* xmm1 = cd */

    /* ---- density: result in xmm0 ---- */
    vmovsd  (%r14), %xmm8
    vmovsd  (%r15), %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm13, %xmm8
    vmulsd  %xmm3, %xmm1, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0
    vsubsd  %xmm10, %xmm0, %xmm0
    vmovsd  24(%rsp), %xmm8
    vmaxsd  %xmm8, %xmm0, %xmm0    /* xmm0 = newdens */
    vmovsd  %xmm0, 0(%r12)

    /* ---- x momentum -> vx (xmm4), accumulate speed2 in xmm10 ---- */
    vmovsd  8(%r14), %xmm8
    vmovsd  8(%r15), %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vmulsd  %xmm2, %xmm14, %xmm8
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm8, %xmm4, %xmm4
    vsubsd  %xmm10, %xmm4, %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4     /* new vx */
    vmovsd  %xmm4, 8(%r12)
    vmulsd  %xmm4, %xmm4, %xmm10    /* speed2 = vx^2 */

    /* ---- y momentum -> vy (xmm5) ---- */
    vmovsd  16(%r14), %xmm8
    vmovsd  16(%r15), %xmm14
    vsubsd  %xmm8, %xmm14, %xmm14
    vmulsd  %xmm7, %xmm14, %xmm14
    vmulsd  %xmm2, %xmm15, %xmm8
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm8, %xmm5, %xmm5
    vsubsd  %xmm14, %xmm5, %xmm5
    vdivsd  %xmm0, %xmm5, %xmm5     /* new vy */
    vmovsd  %xmm5, 16(%r12)
    vmulsd  %xmm5, %xmm5, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10  /* speed2 += vy^2 */

    /* ---- z momentum -> vz (xmm6) ---- */
    vmovsd  24(%r14), %xmm8
    vmovsd  24(%r15), %xmm15
    vsubsd  %xmm8, %xmm15, %xmm15
    vmulsd  %xmm7, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm11, %xmm8
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm8, %xmm6, %xmm6
    vsubsd  %xmm15, %xmm6, %xmm6
    vdivsd  %xmm0, %xmm6, %xmm6     /* new vz */
    vmovsd  %xmm6, 24(%r12)
    vmulsd  %xmm6, %xmm6, %xmm15
    vaddsd  %xmm15, %xmm10, %xmm10  /* speed2 += vz^2 */

    /* ---- energy -> etot (xmm9) ---- */
    vmovsd  32(%r14), %xmm8
    vmovsd  32(%r15), %xmm1
    vsubsd  %xmm8, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmulsd  %xmm2, %xmm12, %xmm8
    vmulsd  %xmm3, %xmm9, %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vsubsd  %xmm1, %xmm9, %xmm9     /* conserved energy */
    vdivsd  %xmm0, %xmm9, %xmm9     /* new etot (pre-clamp) */
    vmovsd  32(%rsp), %xmm8         /* smalle */
    vmaxsd  %xmm8, %xmm9, %xmm9     /* new etot */
    vmovsd  %xmm9, 32(%r12)

    /* internal energy = etot - 0.5*speed2, clamp smalle */
    vmulsd  .Lhalf(%rip), %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm1
    vmovsd  32(%rsp), %xmm8
    vmaxsd  %xmm8, %xmm1, %xmm1
    vmovsd  %xmm1, 40(%r12)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    addq    $40, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
.Ldone:
    ret

.size spark_rkupdate, .-spark_rkupdate

.section .rodata
.align 8
.Lhalf:
    .double 0.5
