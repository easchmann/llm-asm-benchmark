    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

/* void spark_rkupdate(long n, const double *s0, double *s,
                       const double *flux, double dt, double dx,
                       double c1, double c2, double c3,
                       double smalldens, double smalle)
   rdi=n  rsi=s0  rdx=s  rcx=flux
   xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle
*/
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    vdivsd  %xmm1, %xmm0, %xmm7            /* r = dt/dx */
    vbroadcastsd %xmm2, %ymm8              /* c1 */
    vbroadcastsd %xmm3, %ymm9              /* c2 */
    vbroadcastsd %xmm4, %ymm10             /* c3 */
    vbroadcastsd %xmm7, %ymm7              /* r */
    vmulpd  %ymm7, %ymm10, %ymm10          /* c3*r */

    vmovapd %xmm5, %xmm11                  /* smalldens */
    vmovapd %xmm6, %xmm12                  /* smalle */
    vmovsd  .Lhalf(%rip), %xmm13           /* 0.5 */
    vmovsd  .Lone(%rip), %xmm14            /* 1.0 */

    xorq    %r8, %r8                       /* i = 0 */

.Lloop:
    movq    %r8, %r9
    imulq   $48, %r9, %r9
    movq    %r8, %r10
    imulq   $40, %r10, %r10

    leaq    (%rsi,%r9), %rax               /* a  = s0 + 6i */
    leaq    (%rdx,%r9), %r11               /* b  = s  + 6i */
    addq    %rcx, %r10                     /* fl = flux + 5i */

    /* u0[0..3] = rho0 * {1, vx0, vy0, vz0} */
    vbroadcastsd (%rax), %ymm0             /* rho0 */
    vmovupd (%rax), %ymm1
    vblendpd $1, %ymm14, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    /* us[0..3] = rho* * {1, vx*, vy*, vz*} */
    vbroadcastsd (%r11), %ymm3             /* rho* */
    vmovupd (%r11), %ymm4
    vblendpd $1, %ymm14, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4

    /* u = c1*u0 + c2*us - (c3*r)*(fr-fl) */
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 40(%r10), %ymm5
    vmovupd (%r10), %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm5, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm1            /* u[0..3] */

    /* u[4] */
    vmulsd  32(%rax), %xmm0, %xmm5         /* rho0*e0 */
    vmulsd  %xmm8, %xmm5, %xmm5
    vmulsd  32(%r11), %xmm3, %xmm6         /* rho**e* */
    vmulsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  72(%r10), %xmm6
    vsubsd  32(%r10), %xmm6, %xmm6
    vmulsd  %xmm10, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5            /* u[4] */

    /* rho = u[0] > smalldens ? u[0] : smalldens */
    vmaxsd  %xmm11, %xmm1, %xmm0

    /* velocities */
    vbroadcastsd %xmm0, %ymm2
    vdivpd  %ymm2, %ymm1, %ymm4            /* lanes 1..3 = vx,vy,vz */

    /* e = max(smalle, u[4]/rho) */
    vdivsd  %xmm0, %xmm5, %xmm5
    vmaxsd  %xmm5, %xmm12, %xmm5

    vextractf128 $1, %ymm4, %xmm6          /* vy, vz */
    vpermilpd $1, %xmm4, %xmm7             /* vx */

    vmovsd  %xmm0, (%r11)
    vmovsd  %xmm7, 8(%r11)
    vmovupd %xmm6, 16(%r11)
    vmovsd  %xmm5, 32(%r11)

    /* ei = e - 0.5*(vx^2+vy^2+vz^2) */
    vmulsd  %xmm7, %xmm7, %xmm1
    vmulsd  %xmm6, %xmm6, %xmm2
    vpermilpd $1, %xmm6, %xmm3
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm5, %xmm1
    vmaxsd  %xmm1, %xmm12, %xmm1
    vmovsd  %xmm1, 40(%r11)

    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    vzeroupper
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:  .double 0.5
.Lone:   .double 1.0

    .section .note.GNU-stack,"",@progbits
