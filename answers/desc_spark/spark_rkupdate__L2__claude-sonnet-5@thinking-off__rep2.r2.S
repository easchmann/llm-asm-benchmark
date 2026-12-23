/* spark_rkupdate - Runge-Kutta stage update
 *
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                      double dt, double dx, double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Args (SysV AMD64):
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

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save scalar args into stack slots (local vars) so we can use xmm
       registers freely in the loop. Stack: after 5 pushes, rsp%16==8,
       so subq 88 keeps 16-byte alignment is not required here since we
       don't call anything; but keep it tidy. */
    subq    $96, %rsp

    movsd   %xmm0, 0(%rsp)    /* dt */
    movsd   %xmm1, 8(%rsp)    /* dx */
    movsd   %xmm2, 16(%rsp)   /* c1 = a */
    movsd   %xmm3, 24(%rsp)   /* c2 = b */
    movsd   %xmm4, 32(%rsp)   /* c3 = c */
    movsd   %xmm5, 40(%rsp)   /* smalldens */
    movsd   %xmm6, 48(%rsp)   /* smalle */

    /* theta = c * dt */
    mulsd   0(%rsp), %xmm4
    movsd   %xmm4, 56(%rsp)   /* theta */

    /* invdx = 1/dx */
    movsd   8(%rsp), %xmm0
    movsd   .Lone(%rip), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 64(%rsp)   /* invdx */

    /* save pointers: rsi=s0, rdx=s, rcx=flux */
    movq    %rsi, %r8         /* s0 ptr */
    movq    %rdx, %r9         /* s ptr */
    movq    %rcx, %r10        /* flux ptr */
    movq    %rdi, %r11        /* n */
    xorq    %rax, %rax        /* i = 0 */

.Lloop:
    cmpq    %r11, %rax
    jge     .Lend_loop

    /* compute pointers for this iteration */
    /* s0_i = s0 + i*48 */
    movq    %rax, %r12
    imulq   $48, %r12, %r12
    leaq    (%r8, %r12), %r13   /* r13 = s0_i */
    leaq    (%r9, %r12), %r14   /* r14 = s_i */

    /* flux_left = flux + i*5*8 = flux + i*40 */
    movq    %rax, %r15
    imulq   $40, %r15, %r15
    leaq    (%r10, %r15), %rbx  /* rbx = flux face i (left) */
    leaq    40(%rbx), %rcx      /* rcx = flux face i+1 (right) */

    /* Load U0 components (rho0, m0x,m0y,m0z, E0) */
    /* s0 layout: [rho, vx, vy, vz, q, e] */
    movsd   (%r13), %xmm8        /* rho0 */
    movsd   8(%r13), %xmm9       /* vx0 */
    movsd   16(%r13), %xmm10     /* vy0 */
    movsd   24(%r13), %xmm11     /* vz0 */
    movsd   32(%r13), %xmm12     /* q0 */

    /* compute U0 momentum and energy: m0 = rho0*v0 ; E0 = rho0*q0 */
    mulsd   %xmm8, %xmm9         /* m0x */
    mulsd   %xmm8, %xmm10        /* m0y */
    mulsd   %xmm8, %xmm11        /* m0z */
    movsd   %xmm8, %xmm13
    mulsd   %xmm12, %xmm13       /* E0 */
    /* xmm8=rho0, xmm9=m0x, xmm10=m0y, xmm11=m0z, xmm13=E0 */

    /* Load Us components from s (current state s) */
    movsd   (%r14), %xmm0        /* rhoS */
    movsd   8(%r14), %xmm1       /* vxS */
    movsd   16(%r14), %xmm2      /* vyS */
    movsd   24(%r14), %xmm3      /* vzS */
    movsd   32(%r14), %xmm4      /* qS */

    mulsd   %xmm0, %xmm1         /* mSx */
    mulsd   %xmm0, %xmm2         /* mSy */
    mulsd   %xmm0, %xmm3         /* mSz */
    movsd   %xmm0, %xmm5
    mulsd   %xmm4, %xmm5         /* ES */
    /* xmm0=rhoS, xmm1=mSx, xmm2=mSy, xmm3=mSz, xmm5=ES */

    /* Load fluxes: order mass, px, py, pz, energy */
    movsd   (%rbx), %xmm6        /* Fleft_mass */
    movsd   (%rcx), %xmm7        /* Fright_mass */
    subsd   %xmm6, %xmm7         /* Fright - Fleft */
    mulsd   64(%rsp), %xmm7      /* DF_mass = diff / dx */
    movsd   56(%rsp), %xmm6      /* theta */
    mulsd   %xmm6, %xmm7         /* theta*DF_mass */

    /* rho~ = a*rho0 + b*rhoS - theta*DF_mass */
    movsd   16(%rsp), %xmm14     /* a */
    movsd   24(%rsp), %xmm15     /* b */
    mulsd   %xmm14, %xmm8        /* a*rho0 */
    mulsd   %xmm15, %xmm0        /* b*rhoS */
    addsd   %xmm0, %xmm8         /* a*rho0+b*rhoS */
    subsd   %xmm7, %xmm8         /* rho~ */

    /* momentum x */
    movsd   8(%rbx), %xmm6
    movsd   8(%rcx), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   64(%rsp), %xmm7
    mulsd   56(%rsp), %xmm7      /* theta*DFx */
    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm14, %xmm9
    mulsd   %xmm15, %xmm1
    addsd   %xmm1, %xmm9
    subsd   %xmm7, %xmm9         /* m~x */

    /* momentum y */
    movsd   16(%rbx), %xmm6
    movsd   16(%rcx), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   64(%rsp), %xmm7
    mulsd   56(%rsp), %xmm7
    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm14, %xmm10
    mulsd   %xmm15, %xmm2
    addsd   %xmm2, %xmm10
    subsd   %xmm7, %xmm10        /* m~y */

    /* momentum z */
    movsd   24(%rbx), %xmm6
    movsd   24(%rcx), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   64(%rsp), %xmm7
    mulsd   56(%rsp), %xmm7
    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm14, %xmm11
    mulsd   %xmm15, %xmm3
    addsd   %xmm3, %xmm11
    subsd   %xmm7, %xmm11        /* m~z */

    /* energy */
    movsd   32(%rbx), %xmm6
    movsd   32(%rcx), %xmm7
    subsd   %xmm6, %xmm7
    mulsd   64(%rsp), %xmm7
    mulsd   56(%rsp), %xmm7
    movsd   16(%rsp), %xmm14
    movsd   24(%rsp), %xmm15
    mulsd   %xmm14, %xmm13
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm13
    subsd   %xmm7, %xmm13        /* E~ */

    /* Now xmm8 = rho~, xmm9=m~x, xmm10=m~y, xmm11=m~z, xmm13=E~ */

    /* rho+ = max(rho~, smalldens) */
    movsd   40(%rsp), %xmm6      /* smalldens */
    maxsd   %xmm6, %xmm8         /* rho+ */

    /* u+ = m~ / rho+ */
    movsd   %xmm8, %xmm0
    divsd   %xmm0, %xmm9         /* ux+ */
    movsd   %xmm8, %xmm0
    divsd   %xmm0, %xmm10        /* uy+ */
    movsd   %xmm8, %xmm0
    divsd   %xmm0, %xmm11        /* uz+ */

    /* q+ = max(e_min, E~/rho+) */
    movsd   %xmm8, %xmm0
    divsd   %xmm0, %xmm13        /* E~/rho+ */
    movsd   48(%rsp), %xmm7      /* smalle */
    maxsd   %xmm7, %xmm13        /* q+ */

    /* k+ = 0.5*|u+|^2 */
    movsd   %xmm9, %xmm0
    mulsd   %xmm9, %xmm0         /* ux^2 */
    movsd   %xmm10, %xmm1
    mulsd   %xmm10, %xmm1        /* uy^2 */
    addsd   %xmm1, %xmm0
    movsd   %xmm11, %xmm1
    mulsd   %xmm11, %xmm1        /* uz^2 */
    addsd   %xmm1, %xmm0
    movsd   .Lhalf(%rip), %xmm1
    mulsd   %xmm1, %xmm0         /* k+ */

    /* e+ = max(e_min, q+ - k+) */
    movsd   %xmm13, %xmm2
    subsd   %xmm0, %xmm2         /* q+ - k+ */
    maxsd   %xmm7, %xmm2         /* e+ */

    /* store results into s_i: rho+, ux+, uy+, uz+, q+, e+ */
    movsd   %xmm8, (%r14)
    movsd   %xmm9, 8(%r14)
    movsd   %xmm10, 16(%r14)
    movsd   %xmm11, 24(%r14)
    movsd   %xmm13, 32(%r14)
    movsd   %xmm2, 40(%r14)

    incq    %rax
    jmp     .Lloop

.Lend_loop:
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lone:
    .quad 0x3ff0000000000000   /* 1.0 */
.Lhalf:
    .quad 0x3fe0000000000000   /* 0.5 */
