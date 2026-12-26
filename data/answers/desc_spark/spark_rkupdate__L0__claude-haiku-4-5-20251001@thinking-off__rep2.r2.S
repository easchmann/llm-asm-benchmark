.globl spark_rkupdate
.type spark_rkupdate, @function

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

spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp           /* allocate space on stack */
    
    /* Save floating point arguments */
    movsd %xmm0, -8(%rbp)    /* dt */
    movsd %xmm1, -16(%rbp)   /* dx */
    movsd %xmm2, -24(%rbp)   /* c1 */
    movsd %xmm3, -32(%rbp)   /* c2 */
    movsd %xmm4, -40(%rbp)   /* c3 */
    movsd %xmm5, -48(%rbp)   /* smalldens */
    movsd %xmm6, -56(%rbp)   /* smalle */

    /* Compute r = dt / dx */
    movsd -8(%rbp), %xmm0
    divsd -16(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)   /* r */

    /* Loop: for (long i = 0; i < n; i++) */
    xor %r8, %r8             /* i = 0 */

.loop_start:
    cmp %rdi, %r8
    jge .loop_end

    /* Calculate offsets */
    mov %r8, %r9
    imul $48, %r9            /* offset = i * 6 * 8 for s0/s */
    mov %r8, %r10
    imul $40, %r10           /* offset = i * 5 * 8 for flux left */
    mov %r10, %r11
    add $40, %r11            /* offset for flux right */

    /* Pointers: a = s0 + 6*i, fl = flux + 5*i, fr = flux + 5*(i+1), b = s + 6*i */
    lea (%rsi, %r9), %rax    /* a */
    lea (%rdx, %r9), %rbx    /* b */
    lea (%rcx, %r10), %r12   /* fl */
    lea (%rcx, %r11), %r13   /* fr */

    /* Local stack layout (relative to %rsp):
     * [0-39]: u0[5] (5 doubles)
     * [40-79]: us[5] (5 doubles)
     * [80-119]: u[5] (5 doubles)
     * [120-...]: temporaries
     */

    /* Compute u0[5] from a */
    movsd (%rax), %xmm0      /* a[DENS] */
    movsd %xmm0, (%rsp)      /* u0[0] */
    movsd 8(%rax), %xmm1     /* a[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)     /* u0[1] */
    movsd 16(%rax), %xmm1    /* a[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)    /* u0[2] */
    movsd 24(%rax), %xmm1    /* a[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsp)    /* u0[3] */
    movsd 32(%rax), %xmm1    /* a[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rsp)    /* u0[4] */

    /* Compute us[5] from b */
    movsd (%rbx), %xmm0      /* b[DENS] */
    movsd %xmm0, 40(%rsp)    /* us[0] */
    movsd 8(%rbx), %xmm1     /* b[VELX] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)    /* us[1] */
    movsd 16(%rbx), %xmm1    /* b[VELY] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 56(%rsp)    /* us[2] */
    movsd 24(%rbx), %xmm1    /* b[VELZ] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 64(%rsp)    /* us[3] */
    movsd 32(%rbx), %xmm1    /* b[ENER] */
    mulsd %xmm0, %xmm1
    movsd %xmm1, 72(%rsp)    /* us[4] */

    /* Load constants for loop */
    movsd -64(%rbp), %xmm7   /* r */
    movsd -24(%rbp), %xmm2   /* c1 */
    movsd -32(%rbp), %xmm3   /* c2 */
    movsd -40(%rbp), %xmm4   /* c3 */

    /* Compute u[v] for v = 0 to 4 */
    /* u[v] = c1 * u0[v] + c2 * us[v] + c3 * -(r * (fr[v] - fl[v])) */
    xor %r14, %r14           /* v = 0 */

.flux_loop:
    cmp $5, %r14
    jge .flux_loop_end

    /* Load u0[v] and us[v] */
    mov %r14, %r15
    imul $8, %r15
    movsd (%rsp, %r15), %xmm0     /* u0[v] */
    movsd 40(%rsp, %r15), %xmm1   /* us[v] */

    /* c1 * u0[v] + c2 * us[v] */
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5            /* c1 * u0[v] */
    movsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6            /* c2 * us[v] */
    addsd %xmm6, %xmm5

    /* Load fr[v] - fl[v] */
    movsd (%r12, %r15), %xmm0     /* fl[v] */
    movsd (%r13, %r15), %xmm1     /* fr[v] */
    subsd %xmm0, %xmm1            /* fr[v] - fl[v] */

    /* r * (fr[v] - fl[v]) */
    mulsd %xmm7, %xmm1

    /* negate and apply c3 */
    movsd .LC1(%rip), %xmm0       /* -1.0 */
    mulsd %xmm0, %xmm1            /* -(r * (fr[v] - fl[v])) */
    mulsd %xmm4, %xmm1            /* c3 * -(r * (fr[v] - fl[v])) */

    /* u[v] = c1*u0[v] + c2*us[v] + c3*-(r*(fr[v]-fl[v])) */
    addsd %xmm1, %xmm5
    movsd %xmm5, 80(%rsp, %r15)   /* u[v] */

    inc %r14
    jmp .flux_loop

.flux_loop_end:
    /* Compute rho = max(u[0], smalldens) */
    movsd 80(%rsp), %xmm0         /* u[0] */
    movsd -48(%rbp), %xmm1        /* smalldens */
    comisd %xmm1, %xmm0
    ja .rho_ok
    movsd %xmm1, %xmm0
.rho_ok:
    movsd %xmm0, 120(%rsp)        /* rho */

    /* Compute velocities vx, vy, vz */
    movsd 88(%rsp), %xmm1         /* u[1] */
    divsd %xmm0, %xmm1
    movsd %xmm1, 128(%rsp)        /* vx */

    movsd 96(%rsp), %xmm1         /* u[2] */
    divsd %xmm0, %xmm1
    movsd %xmm1, 136(%rsp)        /* vy */

    movsd 104(%rsp), %xmm1        /* u[3] */
    divsd %xmm0, %xmm1
    movsd %xmm1, 144(%rsp)        /* vz */

    /* Compute e */
    movsd 112(%rsp), %xmm0        /* u[4] */
    movsd 120(%rsp), %xmm1        /* rho */
    divsd %xmm1, %xmm0
    movsd %xmm0, 152(%rsp)        /* e */

    /* e = max(e, smalle) */
    movsd -56(%rbp), %xmm1        /* smalle */
    comisd %xmm1, %xmm0
    ja .e_ok
    movsd %xmm1, %xmm0
.e_ok:
    movsd %xmm0, 152(%rsp)        /* e updated */

    /* Compute ei = e - 0.5 * (vx^2 + vy^2 + vz^2) */
    movsd 128(%rsp), %xmm0        /* vx */
    mulsd %xmm0, %xmm0            /* vx^2 */
    movsd 136(%rsp), %xmm1        /* vy */
    mulsd %xmm1, %xmm1            /* vy^2 */
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1        /* vz */
    mulsd %xmm1, %xmm1            /* vz^2 */
    addsd %xmm1, %xmm0            /* vx^2 + vy^2 + vz^2 */
    mulsd .LC0(%rip), %xmm0       /* 0.5 * ... */
    movsd 152(%rsp), %xmm1        /* e */
    subsd %xmm0, %xmm1            /* e - 0.5 * ... */
    movsd %xmm1, 160(%rsp)        /* ei */

    /* ei = max(ei, smalle) */
    movsd -56(%rbp), %xmm0        /* smalle */
    comisd %xmm0, %xmm1
    ja .ei_ok
    movsd %xmm0, %xmm1
.ei_ok:
    movsd %xmm1, 160(%rsp)        /* ei updated */

    /* Write results to s */
    movsd 120(%rsp), %xmm0        /* rho */
    movsd %xmm0, (%rbx)           /* b[DENS] */

    movsd 128(%rsp), %xmm0        /* vx */
    movsd %xmm0, 8(%rbx)          /* b[VELX] */

    movsd 136(%rsp), %xmm0        /* vy */
    movsd %xmm0, 16(%rbx)         /* b[VELY] */

    movsd 144(%rsp), %xmm0        /* vz */
    movsd %xmm0, 24(%rbx)         /* b[VELZ] */

    movsd 152(%rsp), %xmm0        /* e */
    movsd %xmm0, 32(%rbx)         /* b[ENER] */

    movsd 160(%rsp), %xmm0        /* ei */
    movsd %xmm0, 40(%rbx)         /* b[EINT] */

    /* Next iteration */
    inc %r8
    jmp .loop_start

.loop_end:
    /* Cleanup and return */
    add $256, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.5
.LC1:
    .double -1.0
