/* spark_rkupdate - Runge-Kutta stage update
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * SysV AMD64 ABI:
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
    .type spark_rkupdate, @function
spark_rkupdate:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48
    pushq   %rbp
    .cfi_def_cfa_offset 56
    .cfi_offset %rbp, -56
    subq    $56, %rsp
    .cfi_def_cfa_offset 112

    /* compute theta = c3 * dt */
    movsd   %xmm0, 0(%rsp)      /* dt (unused after this) */
    movsd   %xmm1, 8(%rsp)      /* dx */
    movsd   %xmm2, 16(%rsp)     /* a = c1 */
    movsd   %xmm3, 24(%rsp)     /* b = c2 */
    mulsd   %xmm0, %xmm4        /* theta = c3*dt */
    movsd   %xmm4, 32(%rsp)     /* theta */
    movsd   %xmm5, 40(%rsp)     /* smalldens */
    movsd   %xmm6, 48(%rsp)     /* smalle */

    movq    %rdi, %r12          /* n */
    movq    %rsi, %r13          /* s0 */
    movq    %rdx, %r14          /* s */
    movq    %rcx, %r15          /* flux */
    xorq    %rbx, %rbx          /* i = 0 */

.Lloop:
    /* pointers for this iteration */
    movq    %rbx, %rax
    imulq   $48, %rax, %r8      /* 6*8 bytes offset into s0/s */
    movq    %rbx, %r9
    imulq   $40, %r9, %r9       /* 5*8 bytes offset for flux face i */

    leaq    (%r13,%r8), %rbp    /* s0 + offset -> cell ptr */
    leaq    (%r14,%r8), %r10    /* s + offset -> cell ptr (also output) */
    leaq    (%r15,%r9), %r11    /* flux face i ptr (F-) */
    leaq    40(%r11), %rcx      /* flux face i+1 ptr (F+), since 5*8=40 */

    /* load s0 cell */
    movsd   (%rbp), %xmm8        /* rho0 */
    movsd   8(%rbp), %xmm9       /* vx0 */
    movsd   16(%rbp), %xmm10     /* vy0 */
    movsd   24(%rbp), %xmm11     /* vz0 */
    movsd   32(%rbp), %xmm12     /* q0 */

    movsd   16(%rsp), %xmm0      /* a */

    movsd   %xmm8, %xmm13
    mulsd   %xmm0, %xmm13        /* rho_acc = a*rho0 */

    movsd   %xmm9, %xmm14
    mulsd   %xmm8, %xmm14        /* rho0*vx0 */
    mulsd   %xmm0, %xmm14        /* a*rho0*vx0 -> mx_acc */

    movsd   %xmm10, %xmm15
    mulsd   %xmm8, %xmm15        /* rho0*vy0 */
    mulsd   %xmm0, %xmm15        /* a*rho0*vy0 -> my_acc */

    movsd   %xmm11, %xmm1
    mulsd   %xmm8, %xmm1         /* rho0*vz0 */
    mulsd   %xmm0, %xmm1         /* a*rho0*vz0 -> mz_acc */

    movsd   %xmm12, %xmm2
    mulsd   %xmm8, %xmm2         /* rho0*q0 */
    mulsd   %xmm0, %xmm2         /* a*rho0*q0 -> E_acc */

    /* Now load s cell and add b*US into accumulators */
    movsd   (%r10), %xmm3        /* rhoS */
    movsd   8(%r10), %xmm4       /* vxS */
    movsd   16(%r10), %xmm5      /* vyS */
    movsd   24(%r10), %xmm6      /* vzS */
    movsd   32(%r10), %xmm7      /* qS */

    movsd   24(%rsp), %xmm0      /* b */

    movsd   %xmm3, %xmm9
    mulsd   %xmm0, %xmm9         /* b*rhoS */
    addsd   %xmm9, %xmm13        /* rho_acc += b*rhoS */

    movsd   %xmm4, %xmm9
    mulsd   %xmm3, %xmm9         /* rhoS*vxS */
    mulsd   %xmm0, %xmm9         /* b*rhoS*vxS */
    addsd   %xmm9, %xmm14        /* mx_acc */

    movsd   %xmm5, %xmm9
    mulsd   %xmm3, %xmm9         /* rhoS*vyS */
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm15        /* my_acc */

    movsd   %xmm6, %xmm9
    mulsd   %xmm3, %xmm9         /* rhoS*vzS */
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm1         /* mz_acc */

    movsd   %xmm7, %xmm9
    mulsd   %xmm3, %xmm9         /* rhoS*qS */
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm2         /* E_acc */

    /* Now subtract theta*DF for each of the 5 components.
       DF_w = (F+[w] - F-[w]) / dx
       accumulator -= theta * DF_w  i.e. accumulator += theta*(F- - F+)/dx
       order in flux: mass, px, py, pz, energy -> matches rho, mx, my, mz, E
     */
    movsd   8(%rsp), %xmm0        /* dx */
    movsd   32(%rsp), %xmm9       /* theta */

    /* mass */
    movsd   (%r11), %xmm3         /* F- mass */
    movsd   (%rcx), %xmm4         /* F+ mass */
    subsd   %xmm4, %xmm3          /* F- - F+ */
    divsd   %xmm0, %xmm3          /* /dx */
    mulsd   %xmm9, %xmm3          /* * theta */
    addsd   %xmm3, %xmm13         /* rho_acc */

    /* x-momentum */
    movsd   8(%r11), %xmm3
    movsd   8(%rcx), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm14

    /* y-momentum */
    movsd   16(%r11), %xmm3
    movsd   16(%rcx), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm15

    /* z-momentum */
    movsd   24(%r11), %xmm3
    movsd   24(%rcx), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm1

    /* energy */
    movsd   32(%r11), %xmm3
    movsd   32(%rcx), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3
    mulsd   %xmm9, %xmm3
    addsd   %xmm3, %xmm2

    /* Now xmm13=rho~, xmm14=mx~, xmm15=my~, xmm1=mz~, xmm2=E~ */

    movsd   40(%rsp), %xmm5       /* smalldens */
    maxsd   %xmm5, %xmm13         /* rho+ = max(rho~, smalldens) */

    /* u+ = m~ / rho+ */
    movsd   %xmm14, %xmm6
    divsd   %xmm13, %xmm6         /* vx+ */
    movsd   %xmm15, %xmm7
    divsd   %xmm13, %xmm7         /* vy+ */
    movsd   %xmm1, %xmm8
    divsd   %xmm13, %xmm8         /* vz+ */

    /* q+ = max(smalle, E~/rho+) */
    movsd   %xmm2, %xmm9
    divsd   %xmm13, %xmm9         /* E~/rho+ */
    movsd   48(%rsp), %xmm10      /* smalle */
    maxsd   %xmm10, %xmm9         /* q+ */

    /* k+ = 0.5*(vx^2+vy^2+vz^2) */
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11         /* vx^2 */
    movsd   %xmm7, %xmm12
    mulsd   %xmm7, %xmm12         /* vy^2 */
    addsd   %xmm12, %xmm11
    movsd   %xmm8, %xmm12
    mulsd   %xmm8, %xmm12         /* vz^2 */
    addsd   %xmm12, %xmm11
    movsd   .Lhalf(%rip), %xmm12
    mulsd   %xmm12, %xmm11         /* k+ */

    /* e+ = max(smalle, q+ - k+) */
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12         /* q+ - k+ */
    maxsd   %xmm10, %xmm12         /* e+ */

    /* store results to s cell: rho+, vx+, vy+, vz+, q+, e+ */
    movsd   %xmm13, (%r10)
    movsd   %xmm6, 8(%r10)
    movsd   %xmm7, 16(%r10)
    movsd   %xmm8, 24(%r10)
    movsd   %xmm9, 32(%r10)
    movsd   %xmm12, 40(%r10)

    incq    %rbx
    cmpq    %r12, %rbx
    jl      .Lloop

    addq    $56, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret
    .cfi_endproc
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
