/* spark_rkupdate - Runge-Kutta stage update
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * SysV x86-64 ABI:
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1 (a)
 *   xmm3 = c2 (b)
 *   xmm4 = c3 (c)
 *   xmm5 = smalldens
 *   xmm6 = smalle
 */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %rbx

    /* Keep constants in xmm8..xmm15 across the loop (not touched elsewhere) */
    movsd   %xmm0, %xmm8      /* dt */
    movsd   %xmm1, %xmm9      /* dx */
    movsd   %xmm2, %xmm10     /* a = c1 */
    movsd   %xmm3, %xmm11     /* b = c2 */
    movsd   %xmm4, %xmm12     /* c = c3 */
    movsd   %xmm5, %xmm13     /* smalldens */
    movsd   %xmm6, %xmm14     /* smalle */

    /* theta = c * dt */
    mulsd   %xmm8, %xmm12     /* xmm12 = theta */

    /* invdx = 1/dx */
    movsd   .Lone(%rip), %xmm15
    divsd   %xmm9, %xmm15     /* xmm15 = 1/dx */

    /* theta/dx into xmm12 */
    mulsd   %xmm15, %xmm12    /* xmm12 = theta/dx */

    xorq    %rax, %rax        /* loop index i */

.Lloop:
    /* pointers:
       s0_i   = rsi + 48*i
       s_i    = rdx + 48*i
       fL     = rcx + 40*i      (face i)
       fR     = rcx + 40*(i+1) (face i+1)
    */
    movq    %rax, %rbx
    imulq   $48, %rbx, %rbx
    leaq    (%rsi, %rbx), %r9      /* s0_i */
    leaq    (%rdx, %rbx), %r10     /* s_i */

    movq    %rax, %r11
    imulq   $40, %r11, %r11
    leaq    (%rcx, %r11), %r12    /* fL */
    leaq    40(%r12), %r13        /* fR = fL + 40 */

    /* Load s0 fields: rho0, vx0, vy0, vz0, q0  (ignore e0) */
    movsd   0(%r9), %xmm0     /* rho0 */
    movsd   8(%r9), %xmm1     /* vx0 */
    movsd   16(%r9), %xmm2    /* vy0 */
    movsd   24(%r9), %xmm3    /* vz0 */
    movsd   32(%r9), %xmm4    /* q0 */

    movsd   %xmm0, %xmm5      /* rho0 copy */
    mulsd   %xmm5, %xmm1      /* m0x */
    mulsd   %xmm5, %xmm2      /* m0y */
    mulsd   %xmm5, %xmm3      /* m0z */
    mulsd   %xmm5, %xmm4      /* E0 */

    movsd   0(%r10), %xmm5    /* rhoS */
    movsd   8(%r10), %xmm6    /* vxS */
    movsd   16(%r10), %xmm7   /* vyS */
    movsd   24(%r10), %xmm15  /* vzS (temporarily use xmm15) */

    mulsd   %xmm5, %xmm6      /* mSx */
    mulsd   %xmm5, %xmm7      /* mSy */
    mulsd   %xmm5, %xmm15     /* mSz */

    /* spill mSz and compute ES = rhoS*qS */
    subq    $16, %rsp
    movsd   %xmm15, (%rsp)    /* spill mSz */

    movsd   32(%r10), %xmm15  /* qS */
    mulsd   %xmm5, %xmm15     /* ES = rhoS*qS */
    movsd   %xmm15, 8(%rsp)   /* spill ES */

    /* Now xmm0=rho0,xmm1=m0x,xmm2=m0y,xmm3=m0z,xmm4=E0,
            xmm5=rhoS,xmm6=mSx,xmm7=mSy, mSz at (rsp), ES at 8(rsp) */

    /* rho~ = a*rho0 + b*rhoS */
    mulsd   %xmm10, %xmm0
    movsd   %xmm5, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm0

    /* mx~ = a*m0x + b*mSx */
    mulsd   %xmm10, %xmm1
    movsd   %xmm6, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm1

    /* my~ = a*m0y + b*mSy */
    mulsd   %xmm10, %xmm2
    movsd   %xmm7, %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm2

    /* mz~ = a*m0z + b*mSz */
    mulsd   %xmm10, %xmm3
    movsd   (%rsp), %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm3

    /* E~ = a*E0 + b*ES */
    mulsd   %xmm10, %xmm4
    movsd   8(%rsp), %xmm15
    mulsd   %xmm11, %xmm15
    addsd   %xmm15, %xmm4

    addq    $16, %rsp

    /* Now subtract theta/dx * (F+ - F-) for each of the 5 components.
       flux order: mass, px, py, pz, energy -> matches rho, mx, my, mz, E */

    /* mass */
    movsd   0(%r13), %xmm15
    subsd   0(%r12), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm0

    /* px */
    movsd   8(%r13), %xmm15
    subsd   8(%r12), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm1

    /* py */
    movsd   16(%r13), %xmm15
    subsd   16(%r12), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm2

    /* pz */
    movsd   24(%r13), %xmm15
    subsd   24(%r12), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm3

    /* energy */
    movsd   32(%r13), %xmm15
    subsd   32(%r12), %xmm15
    mulsd   %xmm12, %xmm15
    subsd   %xmm15, %xmm4

    /* Now xmm0=rho~, xmm1=mx~, xmm2=my~, xmm3=mz~, xmm4=E~ */

    /* rho+ = max(rho~, smalldens) */
    maxsd   %xmm13, %xmm0

    /* u+ = m~/rho+ */
    movsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm1      /* vx+ */
    movsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm2      /* vy+ */
    movsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm3      /* vz+ */

    /* q+ = max(smalle, E~/rho+) */
    movsd   %xmm0, %xmm15
    divsd   %xmm15, %xmm4      /* E~/rho+ */
    movsd   %xmm14, %xmm15
    maxsd   %xmm4, %xmm15
    movsd   %xmm15, %xmm4      /* q+ */

    /* k+ = 0.5*(vx^2+vy^2+vz^2) */
    movsd   %xmm1, %xmm5
    mulsd   %xmm1, %xmm5       /* vx^2 */
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6       /* vy^2 */
    addsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6       /* vz^2 */
    addsd   %xmm6, %xmm5
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm5       /* k+ */

    /* e+ = max(smalle, q+ - k+) */
    movsd   %xmm4, %xmm7
    subsd   %xmm5, %xmm7       /* q+ - k+ */
    movsd   %xmm14, %xmm6
    maxsd   %xmm7, %xmm6       /* e+ */

    /* Store results: rho+, vx+, vy+, vz+, q+, e+ */
    movsd   %xmm0, 0(%r10)
    movsd   %xmm1, 8(%r10)
    movsd   %xmm2, 16(%r10)
    movsd   %xmm3, 24(%r10)
    movsd   %xmm4, 32(%r10)
    movsd   %xmm6, 40(%r10)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

    popq    %rbx
    popq    %r13
    popq    %r12

.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
