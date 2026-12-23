/* call-id: 135184 */
.text
.globl spark_rkupdate
.type spark_rkupdate,@function

/*
void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
                     double dt, double dx, double c1, double c2, double c3,
                     double smalldens, double smalle)

Integer args: n=rdi, s0=rsi, s=rdx, flux=rcx
FP args (xmm): dt=xmm0, dx=xmm1, c1=xmm2, c2=xmm3, c3=xmm4,
               smalldens=xmm5, smalle=xmm6
*/

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* compute r = dt/dx, keep in xmm7 */
    divsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm7        /* xmm7 = r */

    /* Save c1,c2,c3,smalldens,smalle into stack-resident xmm regs by
       keeping them in registers across the loop: we have plenty of xmm
       regs (0-15) so just keep them put. */
    /* xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle xmm7=r */

    movq    %rdi, %r8           /* n */
    movq    %rsi, %r9           /* s0 -> a */
    movq    %rdx, %r10          /* s -> b */
    movq    %rcx, %r11          /* flux -> fl */

    xorq    %rax, %rax          /* i = 0 */

.Lloop:
    /* a = s0 + 6*i (r9 base already advanced each iter) */
    /* fl = flux + 5*i, fr = fl + 5 */
    movsd   (%r9), %xmm8        /* a[DENS] */
    movsd   8(%r9), %xmm9       /* a[VELX] */
    movsd   16(%r9), %xmm10     /* a[VELY] */
    movsd   24(%r9), %xmm11     /* a[VELZ] */
    movsd   32(%r9), %xmm12     /* a[ENER] */

    /* u0[0..4] */
    mulsd   %xmm8, %xmm9        /* u0[1] = dens*velx */
    mulsd   %xmm8, %xmm10       /* u0[2] = dens*vely */
    mulsd   %xmm8, %xmm11       /* u0[3] = dens*velz */
    mulsd   %xmm8, %xmm12       /* u0[4] = dens*ener */
    /* xmm8 = u0[0] = dens */

    /* multiply by c1 -> accumulate into xmm8..xmm12 as c1*u0 */
    mulsd   %xmm2, %xmm8
    mulsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm10
    mulsd   %xmm2, %xmm11
    mulsd   %xmm2, %xmm12

    /* load b = s + 6*i */
    movsd   (%r10), %xmm13      /* b[DENS] */
    movsd   8(%r10), %xmm14     /* b[VELX] */
    movsd   16(%r10), %xmm15    /* b[VELY] */

    /* us[1] = b.dens*b.velx ; us[2] = b.dens*b.vely */
    mulsd   %xmm13, %xmm14
    mulsd   %xmm13, %xmm15

    /* need b[VELZ], b[ENER] too; use xmm1 (dx no longer needed) and xmm0 (dt no longer needed) */
    movsd   24(%r10), %xmm1     /* b[VELZ] */
    movsd   32(%r10), %xmm0     /* b[ENER] */
    mulsd   %xmm13, %xmm1       /* us[3] */
    mulsd   %xmm13, %xmm0       /* us[4] */

    /* us[0] = b[DENS] already in xmm13 */

    /* scale us by c2 and add to accumulators */
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm8       /* u[0] partial */

    mulsd   %xmm3, %xmm14
    addsd   %xmm14, %xmm9       /* u[1] partial */

    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm10      /* u[2] partial */

    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm11       /* u[3] partial */

    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm12       /* u[4] partial */

    /* now compute flux term: c3 * -(r*(fr[v]-fl[v])) for each v, add in */
    /* fl pointer = r11, fr = r11+40 (5*8 bytes) */
    movsd   (%r11), %xmm0
    movsd   40(%r11), %xmm1
    subsd   %xmm0, %xmm1        /* fr[0]-fl[0] */
    mulsd   %xmm7, %xmm1        /* r*(diff) */
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13       /* -(r*diff) */
    mulsd   %xmm4, %xmm13       /* c3 * ... */
    addsd   %xmm13, %xmm8       /* u[0] final */

    movsd   8(%r11), %xmm0
    movsd   48(%r11), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm9        /* u[1] final */

    movsd   16(%r11), %xmm0
    movsd   56(%r11), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm10       /* u[2] final */

    movsd   24(%r11), %xmm0
    movsd   64(%r11), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm11       /* u[3] final */

    movsd   32(%r11), %xmm0
    movsd   72(%r11), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm7, %xmm1
    xorpd   %xmm13, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12       /* u[4] final */

    /* Now xmm8=u[0](dens) xmm9=u[1](momx) xmm10=u[2](momy) xmm11=u[3](momz) xmm12=u[4](mome) */

    /* rho = max(u[0], smalldens) */
    movapd  %xmm8, %xmm0
    maxsd   %xmm5, %xmm0        /* rho */

    /* vx = u[1]/rho, vy=u[2]/rho, vz=u[3]/rho, e=u[4]/rho */
    movapd  %xmm9, %xmm13
    divsd   %xmm0, %xmm13       /* vx */
    movapd  %xmm10, %xmm14
    divsd   %xmm0, %xmm14       /* vy */
    movapd  %xmm11, %xmm15
    divsd   %xmm0, %xmm15       /* vz */
    movapd  %xmm12, %xmm1
    divsd   %xmm0, %xmm1        /* e (raw) */

    /* e = max(smalle, e) -- note original: smalle > e ? smalle : e == max(smalle,e) */
    movapd  %xmm6, %xmm2        /* need c1? c1 no longer needed after this point? 
                                    we still need c1,c2,c3,r for rest of loop iterations,
                                    so don't clobber xmm2(c1),xmm3(c2),xmm4(c3),xmm7(r),xmm5(smalldens),xmm6(smalle) */
    maxsd   %xmm1, %xmm2        /* e = max(smalle, e_raw) ; result in xmm2, but xmm2 holds c1! */

    /* Oops: cannot clobber xmm2 (c1). Use a scratch reg instead. */
    movapd  %xmm1, %xmm9         /* reuse xmm9 (free now) = e_raw copy */
    maxsd   %xmm6, %xmm9         /* e = max(e_raw, smalle) ; xmm6=smalle preserved */

    /* ei = e - 0.5*(vx*vx+vy*vy+vz*vz) */
    movapd  %xmm13, %xmm10
    mulsd   %xmm13, %xmm10       /* vx*vx */
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11       /* vy*vy */
    addsd   %xmm11, %xmm10
    movapd  %xmm15, %xmm12
    mulsd   %xmm15, %xmm12       /* vz*vz */
    addsd   %xmm12, %xmm10       /* sum of squares */
    mulsd   .Lhalf(%rip), %xmm10 /* 0.5 * sum */

    movapd  %xmm9, %xmm1         /* e */
    subsd   %xmm10, %xmm1        /* ei = e - 0.5*sumsq */

    /* eint = max(smalle, ei) */
    maxsd   %xmm6, %xmm1         /* eint */

    /* store results: b[DENS]=rho(xmm0) b[VELX]=vx(xmm13) b[VELY]=vy(xmm14)
       b[VELZ]=vz(xmm15) b[ENER]=e(xmm9) b[EINT]=eint(xmm1) */
    movsd   %xmm0, (%r10)
    movsd   %xmm13, 8(%r10)
    movsd   %xmm14, 16(%r10)
    movsd   %xmm15, 24(%r10)
    movsd   %xmm9, 32(%r10)
    movsd   %xmm1, 40(%r10)

    addq    $48, %r9            /* advance a by 6 doubles */
    addq    $48, %r10           /* advance b by 6 doubles */
    addq    $40, %r11           /* advance fl by 5 doubles */

    incq    %rax
    cmpq    %r8, %rax
    jl      .Lloop

.Ldone:
    ret

.section .rodata
.align 8
.Lhalf:
    .quad 0x3FE0000000000000   /* 0.5 */

.size spark_rkupdate, .-spark_rkupdate
