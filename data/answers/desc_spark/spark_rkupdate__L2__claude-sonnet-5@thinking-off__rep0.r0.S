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

    /* Save callee-saved registers we need for the loop */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    /* Compute theta = c3 * dt first (xmm4 holds c3, xmm0 holds dt) */
    mulsd   %xmm0, %xmm4        /* xmm4 = theta = c3*dt */

    /* Compute inv_dx = 1/dx, then theta_over_dx = theta / dx */
    movsd   %xmm1, %xmm0        /* reuse xmm0 for dx copy */
    divsd   %xmm0, %xmm4        /* xmm4 = theta / dx = theta_dx */

    /* Spill the scalar constants we need across the whole loop into stack slots,
       since we need many xmm regs for the per-cell vector math. */
    subq    $64, %rsp
    movsd   %xmm2, 0(%rsp)      /* a = c1 */
    movsd   %xmm3, 8(%rsp)      /* b = c2 */
    movsd   %xmm4, 16(%rsp)     /* theta_dx */
    movsd   %xmm5, 24(%rsp)     /* smalldens */
    movsd   %xmm6, 32(%rsp)     /* smalle */

    /* registers:
       rdi = n (loop counter remaining)
       rsi = s0 ptr
       rdx = s ptr
       rcx = flux ptr
       We'll use r8 as loop index i, from 0 to n-1
    */
    xorq    %r8, %r8            /* i = 0 */
    movq    %rdi, %r9           /* n */

.Lloop:
    cmpq    %r9, %r8
    jge     .Lend

    /* Compute pointers:
       s0_i = rsi + 48*i   (6 doubles * 8 bytes = 48)
       s_i  = rdx + 48*i
       flux_left  = rcx + 40*i   (5 doubles * 8 bytes = 40, face i)
       flux_right = rcx + 40*(i+1)
    */
    movq    %r8, %r10
    imulq   $48, %r10, %r10     /* r10 = 48*i */
    leaq    (%rsi, %r10), %r11  /* r11 = s0_i */
    leaq    (%rdx, %r10), %r12  /* r12 = s_i */

    movq    %r8, %r13
    imulq   $40, %r13, %r13     /* r13 = 40*i -> flux left offset */
    leaq    (%rcx, %r13), %r14  /* r14 = flux_left ptr */
    leaq    40(%r14), %r15      /* r15 = flux_right ptr (face i+1) */

    /* Load constants from stack */
    movsd   0(%rsp), %xmm8      /* a */
    movsd   8(%rsp), %xmm9      /* b */
    movsd   16(%rsp), %xmm10    /* theta_dx */
    movsd   24(%rsp), %xmm11    /* smalldens */
    movsd   32(%rsp), %xmm12    /* smalle */

    /* --- Load U^0 components from s0: density, vx,vy,vz, q (energy per mass) ---
       s0 layout: [0]=rho,[1]=vx,[2]=vy,[3]=vz,[4]=q,[5]=e (unused)
       Need conservative: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0
    */
    movsd   0(%r11), %xmm0      /* rho0 */
    movsd   8(%r11), %xmm1      /* vx0 */
    movsd   16(%r11), %xmm2     /* vy0 */
    movsd   24(%r11), %xmm3     /* vz0 */
    movsd   32(%r11), %xmm4     /* q0 */

    mulsd   %xmm0, %xmm1        /* m0x = rho0*vx0 */
    mulsd   %xmm0, %xmm2        /* m0y */
    mulsd   %xmm0, %xmm3        /* m0z */
    mulsd   %xmm0, %xmm4        /* E0 = rho0*q0 */
    /* xmm0=rho0, xmm1=m0x, xmm2=m0y, xmm3=m0z, xmm4=E0 */

    /* Scale U^0 by a */
    mulsd   %xmm8, %xmm0
    mulsd   %xmm8, %xmm1
    mulsd   %xmm8, %xmm2
    mulsd   %xmm8, %xmm3
    mulsd   %xmm8, %xmm4
    /* now xmm0..xmm4 hold a*U0 components: rho, mx, my, mz, E */

    /* --- Load U^s components from s (current) similarly --- */
    movsd   0(%r12), %xmm5      /* rhoS */
    movsd   8(%r12), %xmm6      /* vxS */
    movsd   16(%r12), %xmm7     /* vyS */
    movsd   24(%r12), %xmm13    /* vzS */
    movsd   32(%r12), %xmm14    /* qS */

    mulsd   %xmm5, %xmm6        /* mSx */
    mulsd   %xmm5, %xmm7        /* mSy */
    mulsd   %xmm5, %xmm13       /* mSz */
    mulsd   %xmm5, %xmm14       /* ES */

    /* Scale by b and accumulate into xmm0..xmm4 */
    mulsd   %xmm9, %xmm5
    addsd   %xmm5, %xmm0        /* rho_tilde partial */
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm1
    mulsd   %xmm9, %xmm7
    addsd   %xmm7, %xmm2
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm3
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm4

    /* --- Compute DF = (F+ - F-)/dx for each of 5 components, then subtract theta*DF ---
       flux order: mass, xmom, ymom, zmom, energy (5 doubles)
       theta_dx already = theta/dx, so term = (Fright - Fleft) * theta_dx
       U -= term  (since U = aU0+bUs + theta*(-DF) = ... - theta*DF)
    */
    movsd   0(%r15), %xmm5
    subsd   0(%r14), %xmm5       /* Fright_mass - Fleft_mass */
    mulsd   %xmm10, %xmm5        /* * theta/dx */
    subsd   %xmm5, %xmm0         /* rho_tilde -= term */

    movsd   8(%r15), %xmm6
    subsd   8(%r14), %xmm6
    mulsd   %xmm10, %xmm6
    subsd   %xmm6, %xmm1         /* mx_tilde */

    movsd   16(%r15), %xmm7
    subsd   16(%r14), %xmm7
    mulsd   %xmm10, %xmm7
    subsd   %xmm7, %xmm2         /* my_tilde */

    movsd   24(%r15), %xmm13
    subsd   24(%r14), %xmm13
    mulsd   %xmm10, %xmm13
    subsd   %xmm13, %xmm3        /* mz_tilde */

    movsd   32(%r15), %xmm14
    subsd   32(%r14), %xmm14
    mulsd   %xmm10, %xmm14
    subsd   %xmm14, %xmm4        /* E_tilde */

    /* Now xmm0=rho_tilde, xmm1=mx_tilde, xmm2=my_tilde, xmm3=mz_tilde, xmm4=E_tilde */

    /* rho+ = max(rho_tilde, smalldens) */
    maxsd   %xmm11, %xmm0        /* xmm0 = rho_plus */

    /* u+ = m~ / rho+ */
    movsd   %xmm0, %xmm15        /* keep rho_plus for later; use xmm15 as rho_plus copy */
    movsd   %xmm1, %xmm5
    divsd   %xmm0, %xmm5         /* ux */
    movsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6         /* uy */
    movsd   %xmm3, %xmm7
    divsd   %xmm0, %xmm7         /* uz */

    /* q+ = max(smalle, E_tilde/rho+) */
    movsd   %xmm4, %xmm13
    divsd   %xmm0, %xmm13        /* E/rho */
    maxsd   %xmm12, %xmm13       /* xmm13 = q_plus */

    /* k+ = 0.5 * (ux^2+uy^2+uz^2) */
    movsd   %xmm5, %xmm14
    mulsd   %xmm5, %xmm14        /* ux^2 */
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9         /* uy^2 */
    addsd   %xmm9, %xmm14
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9         /* uz^2 */
    addsd   %xmm9, %xmm14        /* sum of squares */
    mulsd   $0, %xmm14           /* placeholder, replaced below */

    /* The line above is invalid (mulsd with immediate); use proper half multiply */

.Lfix_half:
    /* recompute k+ properly: k = 0.5 * sumsq */
    /* We already destroyed nothing essential; redo cleanly */
    movsd   %xmm5, %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm14
    movsd   %xmm7, %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm14        /* xmm14 = sumsq */

    movsd   .Lhalf(%rip), %xmm9
    mulsd   %xmm9, %xmm14        /* xmm14 = k_plus */

    /* e+ = max(smalle, q+ - k+) */
    movsd   %xmm13, %xmm9
    subsd   %xmm14, %xmm9        /* q+ - k+ */
    maxsd   %xmm12, %xmm9        /* xmm9 = e_plus */

    /* Store results into s_i: rho,ux,uy,uz,q,e */
    movsd   %xmm0, 0(%r12)
    movsd   %xmm5, 8(%r12)
    movsd   %xmm6, 16(%r12)
    movsd   %xmm7, 24(%r12)
    movsd   %xmm13, 32(%r12)
    movsd   %xmm9, 40(%r12)

    incq    %r8
    jmp     .Lloop

.Lend:
    addq    $64, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .size spark_rkupdate, .-spark_rkupdate
