/*
 * x86-64 assembly implementation of spark_rkupdate
 * void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = n
 *   rsi = s0
 *   rdx = s
 *   rcx = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1
 *   xmm3 = c2
 *   xmm4 = c3
 *   xmm5 = smalldens
 *   xmm6 = smalle
 */

.globl spark_rkupdate
.type spark_rkupdate, @function

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    /* Save arguments on stack for later use */
    movsd %xmm0, -8(%rbp)   /* dt */
    movsd %xmm1, -16(%rbp)  /* dx */
    movsd %xmm2, -24(%rbp)  /* c1 */
    movsd %xmm3, -32(%rbp)  /* c2 */
    movsd %xmm4, -40(%rbp)  /* c3 */
    movsd %xmm5, -48(%rbp)  /* smalldens */
    movsd %xmm6, -56(%rbp)  /* smalle */

    /* Compute r = dt / dx */
    movsd -8(%rbp), %xmm0
    divsd -16(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)  /* r */

    /* Loop counter and pointers */
    xor %r8, %r8            /* i = 0 */
    jmp .loop_check

.loop_start:
    /* Load pointers for iteration i */
    mov %rsi, %r9           /* s0 */
    mov %rdx, %r10          /* s */
    mov %rcx, %r11          /* flux */

    /* a = s0 + 6*i, fl = flux + 5*i, fr = flux + 5*(i+1) */
    mov %r8, %r12
    imul $6, %r12
    imul $8, %r12           /* offset in bytes for s0 */
    mov %r8, %r13
    imul $5, %r13
    imul $8, %r13           /* offset in bytes for flux left */
    mov %r13, %r14
    add $40, %r14           /* offset for flux right (5*8 more) */

    lea (%r9, %r12), %rax   /* a = s0 + 6*i*8 */
    lea (%r11, %r13), %rbx  /* fl = flux + 5*i*8 */
    lea (%r11, %r14), %r15  /* fr = flux + 5*(i+1)*8 */
    mov %rdx, %r10
    add %r12, %r10          /* b = s + 6*i*8 */

    /* Compute u0[5] from a */
    movsd (%rax), %xmm0     /* a[DENS] */
    movsd %xmm0, (%rsp)     /* u0[0] = a[DENS] */
    movsd 8(%rax), %xmm1    /* a[VELX] */
    mulsd %xmm0, %xmm1      /* a[DENS] * a[VELX] */
    movsd %xmm1, 8(%rsp)    /* u0[1] */
    movsd 16(%rax), %xmm1   /* a[VELY] */
    mulsd (%rax), %xmm1     /* a[DENS] * a[VELY] */
    movsd %xmm1, 16(%rsp)   /* u0[2] */
    movsd 24(%rax), %xmm1   /* a[VELZ] */
    mulsd (%rax), %xmm1     /* a[DENS] * a[VELZ] */
    movsd %xmm1, 24(%rsp)   /* u0[3] */
    movsd 32(%rax), %xmm1   /* a[ENER] */
    mulsd (%rax), %xmm1     /* a[DENS] * a[ENER] */
    movsd %xmm1, 32(%rsp)   /* u0[4] */

    /* Compute us[5] from b (current s values) */
    movsd (%r10), %xmm0     /* b[DENS] */
    movsd %xmm0, 40(%rsp)   /* us[0] = b[DENS] */
    movsd 8(%r10), %xmm1    /* b[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)   /* us[1] */
    movsd 16(%r10), %xmm1   /* b[VELY] */
    mulsd (%r10), %xmm1
    movsd %xmm1, 56(%rsp)   /* us[2] */
    movsd 24(%r10), %xmm1   /* b[VELZ] */
    mulsd (%r10), %xmm1
    movsd %xmm1, 64(%rsp)   /* us[3] */
    movsd 32(%r10), %xmm1   /* b[ENER] */
    mulsd (%r10), %xmm1
    movsd %xmm1, 72(%rsp)   /* us[4] */

    /* Compute u[5] for each component */
    movsd -64(%rbp), %xmm7  /* r */
    movsd -24(%rbp), %xmm2  /* c1 */
    movsd -32(%rbp), %xmm3  /* c2 */
    movsd -40(%rbp), %xmm4  /* c3 */

    /* Component 0 (density) */
    movsd (%rsp), %xmm0     /* u0[0] */
    mulsd %xmm2, %xmm0      /* c1 * u0[0] */
    movsd 40(%rsp), %xmm1   /* us[0] */
    mulsd %xmm3, %xmm1      /* c2 * us[0] */
    addsd %xmm1, %xmm0
    movsd (%rbx), %xmm1     /* fl[0] */
    movsd (%r15), %xmm5     /* fr[0] */
    subsd %xmm1, %xmm5      /* fr[0] - fl[0] */
    mulsd %xmm7, %xmm5      /* r * (fr[0] - fl[0]) */
    mulsd .LC1(%rip), %xmm5 /* multiply by -1.0 */
    mulsd %xmm4, %xmm5      /* c3 * ... */
    addsd %xmm5, %xmm0
    movsd %xmm0, 80(%rsp)   /* u[0] */

    /* Component 1 (x-momentum) */
    movsd 8(%rsp), %xmm0    /* u0[1] */
    mulsd %xmm2, %xmm0
    movsd 48(%rsp), %xmm1   /* us[1] */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rbx), %xmm1    /* fl[1] */
    movsd 8(%r15), %xmm5    /* fr[1] */
    subsd %xmm1, %xmm5
    mulsd %xmm7, %xmm5
    mulsd .LC1(%rip), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    movsd %xmm0, 88(%rsp)   /* u[1] */

    /* Component 2 (y-momentum) */
    movsd 16(%rsp), %xmm0   /* u0[2] */
    mulsd %xmm2, %xmm0
    movsd 56(%rsp), %xmm1   /* us[2] */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rbx), %xmm1   /* fl[2] */
    movsd 16(%r15), %xmm5   /* fr[2] */
    subsd %xmm1, %xmm5
    mulsd %xmm7, %xmm5
    mulsd .LC1(%rip), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    movsd %xmm0, 96(%rsp)   /* u[2] */

    /* Component 3 (z-momentum) */
    movsd 24(%rsp), %xmm0   /* u0[3] */
    mulsd %xmm2, %xmm0
    movsd 64(%rsp), %xmm1   /* us[3] */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rbx), %xmm1   /* fl[3] */
    movsd 24(%r15), %xmm5   /* fr[3] */
    subsd %xmm1, %xmm5
    mulsd %xmm7, %xmm5
    mulsd .LC1(%rip), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    movsd %xmm0, 104(%rsp)  /* u[3] */

    /* Component 4 (energy) */
    movsd 32(%rsp), %xmm0   /* u0[4] */
    mulsd %xmm2, %xmm0
    movsd 72(%rsp), %xmm1   /* us[4] */
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rbx), %xmm1   /* fl[4] */
    movsd 32(%r15), %xmm5   /* fr[4] */
    subsd %xmm1, %xmm5
    mulsd %xmm7, %xmm5
    mulsd .LC1(%rip), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm0
    movsd %xmm0, 112(%rsp)  /* u[4] */

    /* Compute rho */
    movsd 80(%rsp), %xmm0   /* u[0] */
    movsd -48(%rbp), %xmm1  /* smalldens */
    ucomisd %xmm1, %xmm0
    ja .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, -72(%rbp)  /* rho */

    /* Compute velocities */
    movsd 88(%rsp), %xmm1   /* u[1] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -80(%rbp)  /* vx */

    movsd 96(%rsp), %xmm1   /* u[2] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)  /* vy */

    movsd 104(%rsp), %xmm1  /* u[3] */
    divsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)  /* vz */

    /* Compute e */
    movsd 112(%rsp), %xmm0  /* u[4] */
    movsd -72(%rbp), %xmm1  /* rho */
    divsd %xmm1, %xmm0
    movsd %xmm0, -104(%rbp) /* e */

    /* e = max(e, smalle) */
    movsd -56(%rbp), %xmm1  /* smalle */
    ucomisd %xmm1, %xmm0
    ja .e_ok
    movsd %xmm1, %xmm0
.e_ok:
    movsd %xmm0, -104(%rbp) /* e updated */

    /* Compute ei = e - 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd -80(%rbp), %xmm1  /* vx */
    mulsd %xmm1, %xmm1      /* vx^2 */
    movsd -88(%rbp), %xmm2  /* vy */
    mulsd %xmm2, %xmm2      /* vy^2 */
    addsd %xmm2, %xmm1      /* vx^2 + vy^2 */
    movsd -96(%rbp), %xmm2  /* vz */
    mulsd %xmm2, %xmm2      /* vz^2 */
    addsd %xmm2, %xmm1      /* vx^2 + vy^2 + vz^2 */
    movsd .LC0(%rip), %xmm2 /* 0.5 */
    mulsd %xmm2, %xmm1      /* 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd -104(%rbp), %xmm0 /* e */
    subsd %xmm1, %xmm0      /* e - 0.5 * ... */
    movsd %xmm0, -112(%rbp) /* ei */

    /* ei = max(ei, smalle) */
    movsd -56(%rbp), %xmm1  /* smalle */
    ucomisd %xmm1, %xmm0
    ja .ei_ok
    movsd %xmm1, %xmm0
.ei_ok:
    movsd %xmm0, -112(%rbp) /* ei updated */

    /* Write results to s */
    movsd -72(%rbp), %xmm0  /* rho */
    movsd %xmm0, (%r10)     /* b[DENS] */

    movsd -80(%rbp), %xmm0  /* vx */
    movsd %xmm0, 8(%r10)    /* b[VELX] */

    movsd -88(%rbp), %xmm0  /* vy */
    movsd %xmm0, 16(%r10)   /* b[VELY] */

    movsd -96(%rbp), %xmm0  /* vz */
    movsd %xmm0, 24(%r10)   /* b[VELZ] */

    movsd -104(%rbp), %xmm0 /* e */
    movsd %xmm0, 32(%r10)   /* b[ENER] */

    movsd -112(%rbp), %xmm0 /* ei */
    movsd %xmm0, 40(%r10)   /* b[EINT] */

    /* Increment loop counter */
    inc %r8

.loop_check:
    cmp %rdi, %r8
    jl .loop_start

    /* Cleanup and return */
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0:
    .double 0.5
.LC1:
    .double -1.0
