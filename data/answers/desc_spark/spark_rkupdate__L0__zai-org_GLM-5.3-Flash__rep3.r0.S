/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smale)
 *
 * System V AMD64 args:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 */
    .text
    .globl spark_rkupdate
    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .text

spark_rkupdate:
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rcx, %r8              /* r8 = flux base pointer */
    lea  (%rdi,%rdi,2), %r12    /* 3n */
    shl  $4, %r12               /* r12 = 48*n = end byte offset for cells */
    xor  %edi, %edi             /* rdi = 48*i  (cell byte offset) */
    xor  %ecx, %ecx             /* rcx = 40*i  (flux byte offset) */

    /* r = dt / dx */
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7          /* xmm7 = r */
    /* nr = -c3 * r  (so the update term is nr * (fr[v] - fl[v])) */
    mulsd %xmm7, %xmm4          /* xmm4 = c3 * r */
    xorpd %xmm0, %xmm0
    subsd %xmm4, %xmm0          /* xmm0 = nr = -(c3*r) */
    movsd %xmm2, %xmm15         /* xmm15 = c1 */
    movsd %xmm3, %xmm14         /* xmm14 = c2 */

.Lloop:
    lea  (%rsi,%rdi), %r13      /* a = s0 + 6*i   */
    lea  (%rdx,%rdi), %r14      /* b = s  + 6*i   */
    lea  (%r8,%rcx), %r15       /* fl = flux + 5*i (fr = fl + 40 bytes) */

    movsd (%r13), %xmm9         /* a0 = a[DENS] */
    movsd (%r14), %xmm10        /* b0 = b[DENS] (b[EINT] is never read) */

    /* ---- v = 0 (mass) : u0 = c1*a0 + c2*b0 + nr*(fr[0]-fl[0]) ---- */
    movsd %xmm9, %xmm1
    mulsd %xmm15, %xmm1         /* c1 * a0   (u0[0] = a0) */
    movsd %xmm10, %xmm2
    mulsd %xmm14, %xmm2         /* c2 * b0   (us[0] = b0) */
    addsd %xmm2, %xmm1
    movsd 40(%r15), %xmm2       /* fr[0] */
    subsd (%r15), %xmm2         /* fr[0] - fl[0] */
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1          /* u[0] */
    maxsd %xmm5, %xmm1          /* rho = max(u0, smalldens) */
    movsd %xmm1, (%r14)         /* b[DENS] = rho */

    /* ---- v = 1 (x-momentum) : u1 = c1*(a0*a1) + c2*(b0*b1) + nr*df1 ---- */
    movsd 8(%r13), %xmm2
    mulsd %xmm9, %xmm2
    movsd 8(%r14), %xmm3
    mulsd %xmm10, %xmm3
    mulsd %xmm15, %xmm2
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    movsd 48(%r15), %xmm3       /* fr[1] */
    subsd 8(%r15), %xmm3        /* fr[1] - fl[1] */
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2          /* u[1] */
    divsd %xmm1, %xmm2          /* vx = u1 / rho */
    movsd %xmm2, 8(%r14)        /* b[VELX] = vx */

    /* ---- v = 2 (y-momentum) ---- */
    movsd 16(%r13), %xmm3
    mulsd %xmm9, %xmm3
    movsd 16(%r14), %xmm4
    mulsd %xmm10, %xmm4
    mulsd %xmm15, %xmm3
    mulsd %xmm14, %xmm4
    addsd %xmm4, %xmm3
    movsd 56(%r15), %xmm4       /* fr[2] */
    subsd 16(%r15), %xmm4       /* fr[2] - fl[2] */
    mulsd %xmm0, %xmm4
    addsd %xmm4, %xmm3          /* u[2] */
    divsd %xmm1, %xmm3          /* vy = u2 / rho */
    movsd %xmm3, 16(%r14)       /* b[VELY] = vy */

    /* ---- v = 3 (z-momentum) ---- */
    movsd 24(%r13), %xmm4
    mulsd %xmm9, %xmm4
    movsd 24(%r14), %xmm11
    mulsd %xmm10, %xmm11
    mulsd %xmm15, %xmm4
    mulsd %xmm14, %xmm11
    addsd %xmm11, %xmm4
    movsd 64(%r15), %xmm11      /* fr[3] */
    subsd 24(%r15), %xmm11      /* fr[3] - fl[3] */
    mulsd %xmm0, %xmm11
    addsd %xmm11, %xmm4         /* u[3] */
    divsd %xmm1, %xmm4          /* vz = u3 / rho */
    movsd %xmm4, 24(%r14)       /* b[VELZ] = vz */

    /* ---- v = 4 (energy) ---- */
    movsd 32(%r13), %xmm11
    mulsd %xmm9, %xmm11
    movsd 32(%r14), %xmm12
    mulsd %xmm10, %xmm12
    mulsd %xmm15, %xmm11
    mulsd %xmm14, %xmm12
    addsd %xmm12, %xmm11
    movsd 72(%r15), %xmm12      /* fr[4] */
    subsd 32(%r15), %xmm12      /* fr[4] - fl[4] */
    mulsd %xmm0, %xmm12
    addsd %xmm12, %xmm11        /* u[4] */
    divsd %xmm1, %xmm11         /* e = u4 / rho */
    maxsd %xmm6, %xmm11         /* e = max(e, smalle) */
    movsd %xmm11, 32(%r14)      /* b[ENER] = e */

    /* ---- internal energy: ei = e - 0.5*(vx^2 + vy^2 + vz^2) ---- */
    movsd .Lhalf(%rip), %xmm10  /* 0.5 (b0 no longer needed) */
    movsd %xmm2, %xmm12
    mulsd %xmm2, %xmm12         /* vx^2 */
    movsd %xmm3, %xmm13
    mulsd %xmm3, %xmm13         /* vy^2 */
    addsd %xmm13, %xmm12
    movsd %xmm4, %xmm13
    mulsd %xmm4, %xmm13         /* vz^2 */
    addsd %xmm13, %xmm12
    mulsd %xmm10, %xmm12        /* 0.5 * (vx^2+vy^2+vz^2) */
    subsd %xmm12, %xmm11        /* ei */
    maxsd %xmm6, %xmm11         /* ei = max(ei, smalle) */
    movsd %xmm11, 40(%r14)      /* b[EINT] = ei */

    add $48, %rdi
    add $40, %rcx
    cmp %r12, %rdi
    jne .Lloop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
