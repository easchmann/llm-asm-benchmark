/* spark_rkupdate - Runge-Kutta stage update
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
    .type spark_rkupdate,@function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Save needed scalars on stack (we'll use many xmm regs via stack spill
       because we don't want to rely on too many callee-saved xmm regs count
       issues; SSE2 only needs xmm0-xmm15, all caller-saved, so it's fine). */

    /* Push integer regs we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Allocate stack space to save scalar doubles that we need to keep
       across the loop: dt, dx, c1, c2, c3, smalldens, smalle -> theta = c3*dt
       We'll compute theta = c3*dt now, and save dx (for division), c1,c2,
       smalldens, smalle.
    */
    subq    $64, %rsp

    /* theta = c3 * dt */
    mulsd   %xmm0, %xmm4        /* xmm4 = c3*dt = theta */
    movsd   %xmm4, 0(%rsp)      /* theta */
    movsd   %xmm1, 8(%rsp)      /* dx */
    movsd   %xmm2, 16(%rsp)     /* c1 = a */
    movsd   %xmm3, 24(%rsp)     /* c2 = b */
    movsd   %xmm5, 32(%rsp)     /* smalldens */
    movsd   %xmm6, 40(%rsp)     /* smalle */

    /* n in r12, pointers in r13(s0), r14(s), r15(flux) */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    xorq    %rbx, %rbx          /* i = 0 */

.Lloop:
    cmpq    %r12, %rbx
    jge     .Lend_loop

    /* Load theta, dx, a, b, smalldens, smalle into regs for this iter */
    movsd   0(%rsp), %xmm8      /* theta */
    movsd   8(%rsp), %xmm9      /* dx */
    movsd   16(%rsp), %xmm10    /* a */
    movsd   24(%rsp), %xmm11    /* b */
    movsd   32(%rsp), %xmm12    /* smalldens */
    movsd   40(%rsp), %xmm13    /* smalle */

    /* compute theta/dx */
    movsd   %xmm8, %xmm14
    divsd   %xmm9, %xmm14       /* xmm14 = theta/dx */

    /* pointers to s0[i], s[i] : each cell 6 doubles = 48 bytes */
    movq    %rbx, %rax
    imulq   $48, %rax
    leaq    (%r13,%rax), %r8    /* s0 + i*48  -> cell pointer */
    leaq    (%r14,%rax), %r9    /* s + i*48 */

    /* pointers to flux faces: flux + i*5*8 (left face), flux + (i+1)*5*8 (right face) */
    movq    %rbx, %rax
    imulq   $40, %rax
    leaq    (%r15,%rax), %r10   /* left face pointer (flux[5*i]) */
    leaq    40(%r10), %r11      /* right face pointer (flux[5*(i+1)]) */

    /* Load s0 cell: rho0, vx0, vy0, vz0, q0, e0 (e0 unused) */
    movsd   0(%r8), %xmm0       /* rho0 */
    movsd   8(%r8), %xmm1       /* vx0 */
    movsd   16(%r8), %xmm2      /* vy0 */
    movsd   24(%r8), %xmm3      /* vz0 */
    movsd   32(%r8), %xmm4      /* q0 */

    /* Build U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0) */
    movsd   %xmm1, %xmm5
    mulsd   %xmm0, %xmm5        /* m0x */
    movsd   %xmm2, %xmm6
    mulsd   %xmm0, %xmm6        /* m0y */
    movsd   %xmm3, %xmm7
    mulsd   %xmm0, %xmm7        /* m0z */
    movsd   %xmm4, %xmm15
    mulsd   %xmm0, %xmm15       /* E0 */
    /* xmm0=rho0, xmm5=m0x, xmm6=m0y, xmm7=m0z, xmm15=E0 */

    /* scale by a */
    mulsd   %xmm10, %xmm0
    mulsd   %xmm10, %xmm5
    mulsd   %xmm10, %xmm6
    mulsd   %xmm10, %xmm7
    mulsd   %xmm10, %xmm15
    /* now xmm0,5,6,7,15 hold a*U0 components: rho, mx, my, mz, E */

    /* store intermediate a*U0 to stack temp area for later accumulation,
       using additional stack slots */
    movsd   %xmm0, 48(%rsp)      /* reuse stack beyond saved scalars? need more space */
    /* We need more stack. Let's allocate extra temp area. We'll use registers instead. */

    /* Load s (current) cell: rhoS, vxS, vyS, vzS, qS */
    movsd   0(%r9), %xmm1
    movsd   8(%r9), %xmm2
    movsd   16(%r9), %xmm3
    movsd   24(%r9), %xmm4
    movsd   32(%r9), %xmm8

    /* Build US = (rhoS, rhoS*vxS, rhoS*vyS, rhoS*vzS, rhoS*qS) */
    movsd   %xmm2, %xmm9
    mulsd   %xmm1, %xmm9         /* mSx */
    movsd   %xmm3, %xmm11
    mulsd   %xmm1, %xmm11        /* mSy */
    movsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12        /* mSz */
    movsd   %xmm8, %xmm13
    mulsd   %xmm1, %xmm13        /* ES */
    /* xmm1=rhoS, xmm9=mSx, xmm11=mSy, xmm12=mSz, xmm13=ES */

    /* reload b from stack (we overwrote xmm11 which held b!) */
    movsd   24(%rsp), %xmm14     /* b */
    /* oops: xmm11 was b, now overwritten by mSy; need to redo with careful reg allocation */

    /* ---- Redo this section more carefully using fewer conflicting regs ---- */

    jmp .Lcell_restart

.Lcell_restart:
    /* reload cell pointers (r8,r9,r10,r11 still valid) */

    /* reload theta/dx, a, b, smalldens, smalle fresh from stack */
    movsd   0(%rsp), %xmm8       /* theta */
    movsd   8(%rsp), %xmm9       /* dx */
    movsd   %xmm8, %xmm14
    divsd   %xmm9, %xmm14        /* theta/dx -> xmm14, keep */
    movsd   16(%rsp), %xmm10     /* a */
    movsd   24(%rsp), %xmm13     /* b  (moved to xmm13 to avoid clobber) */

    /* Load s0 cell */
    movsd   0(%r8), %xmm0        /* rho0 */
    movsd   8(%r8), %xmm1        /* vx0 */
    movsd   16(%r8), %xmm2       /* vy0 */
    movsd   24(%r8), %xmm3       /* vz0 */
    movsd   32(%r8), %xmm4       /* q0 */

    mulsd   %xmm0, %xmm1         /* m0x = rho0*vx0 */
    mulsd   %xmm0, %xmm2         /* m0y */
    mulsd   %xmm0, %xmm3         /* m0z */
    mulsd   %xmm0, %xmm4         /* E0 */
    /* xmm0=rho0, xmm1=m0x, xmm2=m0y, xmm3=m0z, xmm4=E0 */

    mulsd   %xmm10, %xmm0
    mulsd   %xmm10, %xmm1
    mulsd   %xmm10, %xmm2
    mulsd   %xmm10, %xmm3
    mulsd   %xmm10, %xmm4
    /* xmm0..xmm4 = a*U0 : rho,mx,my,mz,E */

    /* Load s cell */
    movsd   0(%r9), %xmm5        /* rhoS */
    movsd   8(%r9), %xmm6        /* vxS */
    movsd   16(%r9), %xmm7       /* vyS */
    movsd   24(%r9), %xmm11      /* vzS */
    movsd   32(%r9), %xmm12      /* qS */

    mulsd   %xmm5, %xmm6         /* mSx */
    mulsd   %xmm5, %xmm7         /* mSy */
    mulsd   %xmm5, %xmm11        /* mSz */
    mulsd   %xmm5, %xmm12        /* ES */
    /* xmm5=rhoS, xmm6=mSx, xmm7=mSy, xmm11=mSz, xmm12=ES */

    mulsd   %xmm13, %xmm5
    mulsd   %xmm13, %xmm6
    mulsd   %xmm13, %xmm7
    mulsd   %xmm13, %xmm11
    mulsd   %xmm13, %xmm12
    /* xmm5..12(subset) = b*US : rho,mx,my,mz,E in xmm5,6,7,11,12 */

    addsd   %xmm5, %xmm0         /* rho~ partial = a*rho0+b*rhoS */
    addsd   %xmm6, %xmm1         /* mx~ partial */
    addsd   %xmm7, %xmm2         /* my~ partial */
    addsd   %xmm11, %xmm3        /* mz~ partial */
    addsd   %xmm12, %xmm4        /* E~ partial */

    /* Now subtract theta/dx * (F+ - F-) for each of 5 components */
    /* load left face (r10) and right face (r11), each: mass, mx, my, mz, energy */
    movsd   0(%r10), %xmm5
    movsd   0(%r11), %xmm6
    subsd   %xmm5, %xmm6         /* DF_mass * dx = Fp - Fm */
    mulsd   %xmm14, %xmm6        /* theta/dx * (Fp-Fm) */
    subsd   %xmm6, %xmm0         /* rho~ */

    movsd   8(%r10), %xmm5
    movsd   8(%r11), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm1         /* mx~ */

    movsd   16(%r10), %xmm5
    movsd   16(%r11), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm2         /* my~ */

    movsd   24(%r10), %xmm5
    movsd   24(%r11), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm3         /* mz~ */

    movsd   32(%r10), %xmm5
    movsd   32(%r11), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm14, %xmm6
    subsd   %xmm6, %xmm4         /* E~ */

    /* Now xmm0=rho~, xmm1=mx~, xmm2=my~, xmm3=mz~, xmm4=E~ */

    /* rho+ = max(rho~, smalldens) */
    movsd   32(%rsp), %xmm12     /* smalldens */
    movsd   %xmm0, %xmm13
    maxsd   %xmm12, %xmm13       /* rho+ in xmm13 */

    /* u+ = m~ / rho+ */
    movsd   %xmm1, %xmm5
    divsd   %xmm13, %xmm5        /* ux+ */
    movsd   %xmm2, %xmm6
    divsd   %xmm13, %xmm6        /* uy+ */
    movsd   %xmm3, %xmm7
    divsd   %xmm13, %xmm7        /* uz+ */

    /* q+ = max(e_min, E~ / rho+) */
    movsd   40(%rsp), %xmm8      /* smalle */
    movsd   %xmm4, %xmm9
    divsd   %xmm13, %xmm9        /* E~/rho+ */
    maxsd   %xmm8, %xmm9         /* q+ in xmm9 */

    /* k+ = 0.5*(ux^2+uy^2+uz^2) */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10         /* ux^2 */
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11         /* uy^2 */
    addsd   %xmm11, %xmm10
    movsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11         /* uz^2 */
    addsd   %xmm11, %xmm10         /* sum of squares */
    mulsd   $.Lhalf(%rip), %xmm10 /* placeholder, replaced below */

    /* The mulsd with memory constant above needs proper operand; fix: */
    jmp .Lfix_half

.Lfix_half:
    /* Redo k+ computation properly */
    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm6, %xmm11
    mulsd   %xmm6, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm7, %xmm11
    mulsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm10
    movsd   .Lhalfconst(%rip), %xmm11
    mulsd   %xmm11, %xmm10         /* k+ in xmm10 */

    /* e+ = max(e_min, q+ - k+) */
    movsd   %xmm9, %xmm12
    subsd   %xmm10, %xmm12         /* q+ - k+ */
    maxsd   %xmm8, %xmm12          /* e+ in xmm12 */

    /* Store results: rho+, ux+, uy+, uz+, q+, e+ */
    movsd   %xmm13, 0(%r9)
    movsd   %xmm5, 8(%r9)
    movsd   %xmm6, 16(%r9)
    movsd   %xmm7, 24(%r9)
    movsd   %xmm9, 32(%r9)
    movsd   %xmm12, 40(%r9)

    incq    %rbx
    jmp     .Lloop

.Lend_loop:
    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size spark_rkupdate, . - spark_rkupdate

    .section .rodata
    .align 8
.Lhalfconst:
    .quad 0x3FE0000000000000   /* 0.5 */
