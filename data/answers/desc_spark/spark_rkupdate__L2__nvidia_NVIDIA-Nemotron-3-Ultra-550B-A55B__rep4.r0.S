#include <sys/asm.h>

/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle) */
.section .text
.balign 16
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* keep stack 16-byte aligned */

    /* Arguments (System V AMD64):
       %rdi = n, %rsi = s0, %rdx = s, %rcx = flux,
       %xmm0 = dt, %xmm1 = dx, %xmm2 = c1, %xmm3 = c2,
       %xmm4 = c3, %xmm5 = smalldens, %xmm6 = smalle */

    /* Move pointers and loop bound to callee-saved regs */
    movq    %rdi, %r15          /* n */
    movq    %rsi, %r12          /* s0 */
    movq    %rdx, %r13          /* s */
    movq    %rcx, %r14          /* flux */

    /* Constants in XMM registers */
    movapd  %xmm2, %xmm7        /* a = c1 */
    movapd  %xmm3, %xmm8        /* b = c2 */
    movapd  %xmm4, %xmm9        /* c3 */
    mulsd   %xmm0, %xmm9        /* theta = c3 * dt */
    movapd  %xmm5, %xmm11       /* smalldens */
    movapd  %xmm6, %xmm12       /* smalle */

    /* inv_dx = 1.0 / dx */
    movq    $0x3ff0000000000000, %rax   /* 1.0 as double */
    movq    %rax, %xmm10
    divsd   %xmm1, %xmm10               /* %xmm10 = 1/dx */

    /* 0.5 constant */
    movq    $0x3fe0000000000000, %rax   /* 0.5 as double */
    movq    %rax, %xmm13

    /* Loop index */
    xorq    %rbx, %rbx

.Lloop:
    /* Load fluxes for face i (left) and face i+1 (right) */
    /* Face i at %r14 + 40*%rbx */
    movsd   (%r14,%rbx,8), %xmm0        /* Fm_mass (offset 0) */
    movsd   8(%r14,%rbx,8), %xmm1       /* Fm_xmom */
    movsd   16(%r14,%rbx,8), %xmm2      /* Fm_ymom */
    movsd   24(%r14,%rbx,8), %xmm3      /* Fm_zmom */
    movsd   32(%r14,%rbx,8), %xmm4      /* Fm_energy */

    /* Face i+1 at %r14 + 40*%rbx + 40 */
    movsd   40(%r14,%rbx,8), %xmm5      /* Fp_mass */
    subsd   %xmm0, %xmm5
    mulsd   %xmm10, %xmm5               /* DF_mass */

    movsd   48(%r14,%rbx,8), %xmm6      /* Fp_xmom */
    subsd   %xmm1, %xmm6
    mulsd   %xmm10, %xmm6               /* DF_xmom */

    movsd   56(%r14,%rbx,8), %xmm14     /* Fp_ymom */
    subsd   %xmm2, %xmm14
    mulsd   %xmm10, %xmm14              /* DF_ymom */

    movsd   64(%r14,%rbx,8), %xmm15     /* Fp_zmom */
    subsd   %xmm3, %xmm15
    mulsd   %xmm10, %xmm15              /* DF_zmom */

    movsd   72(%r14,%rbx,8), %xmm0      /* Fp_energy */
    subsd   %xmm4, %xmm0
    mulsd   %xmm10, %xmm0               /* DF_energy */

    /* Now DF: %xmm5=DF_mass, %xmm6=DF_xmom, %xmm14=DF_ymom, %xmm15=DF_zmom, %xmm0=DF_energy */

    /* Compute U^0 and U^s from s0 and s */
    /* s0[i] at %r12 + 48*%rbx */
    /* s[i]  at %r13 + 48*%rbx */

    /* --- Mass --- */
    movsd   (%r12,%rbx,8), %xmm1        /* rho0 */
    movsd   (%r13,%rbx,8), %xmm2        /* rho_s */
    mulsd   %xmm7, %xmm1                /* a*rho0 */
    mulsd   %xmm8, %xmm2                /* b*rho_s */
    addsd   %xmm2, %xmm1                /* a*rho0 + b*rho_s */
    movsd   %xmm5, %xmm2                /* DF_mass */
    mulsd   %xmm9, %xmm2                /* theta*DF_mass */
    subsd   %xmm2, %xmm1                /* rho_tilde */
    maxsd   %xmm11, %xmm1               /* rho_plus = max(rho_tilde, smalldens) */

    /* --- x-momentum --- */
    movsd   (%r12,%rbx,8), %xmm2        /* rho0 */
    movsd   8(%r12,%rbx,8), %xmm3       /* vx0 */
    mulsd   %xmm3, %xmm2                /* rho0*vx0 */
    mulsd   %xmm7, %xmm2                /* a*U0_xmom */
    movsd   (%r13,%rbx,8), %xmm3        /* rho_s */
    movsd   8(%r13,%rbx,8), %xmm4       /* vx_s */
    mulsd   %xmm4, %xmm3                /* rho_s*vx_s */
    mulsd   %xmm8, %xmm3                /* b*Us_xmom */
    addsd   %xmm3, %xmm2                /* a*U0_xmom + b*Us_xmom */
    movsd   %xmm6, %xmm3                /* DF_xmom */
    mulsd   %xmm9, %xmm3                /* theta*DF_xmom */
    subsd   %xmm3, %xmm2                /* mx_tilde */

    /* --- y-momentum --- */
    movsd   (%r12,%rbx,8), %xmm3        /* rho0 */
    movsd   16(%r12,%rbx,8), %xmm4      /* vy0 */
    mulsd   %xmm4, %xmm3                /* rho0*vy0 */
    mulsd   %xmm7, %xmm3                /* a*U0_ymom */
    movsd   (%r13,%rbx,8), %xmm4        /* rho_s */
    movsd   16(%r13,%rbx,8), %xmm5      /* vy_s */
    mulsd   %xmm5, %xmm4                /* rho_s*vy_s */
    mulsd   %xmm8, %xmm4                /* b*Us_ymom */
    addsd   %xmm4, %xmm3                /* a*U0_ymom + b*Us_ymom */
    movsd   %xmm14, %xmm4               /* DF_ymom */
    mulsd   %xmm9, %xmm4                /* theta*DF_ymom */
    subsd   %xmm4, %xmm3                /* my_tilde */

    /* --- z-momentum --- */
    movsd   (%r12,%rbx,8), %xmm4        /* rho0 */
    movsd   24(%r12,%rbx,8), %xmm5      /* vz0 */
    mulsd   %xmm5, %xmm4                /* rho0*vz0 */
    mulsd   %xmm7, %xmm4                /* a*U0_zmom */
    movsd   (%r13,%rbx,8), %xmm5        /* rho_s */
    movsd   24(%r13,%rbx,8), %xmm6      /* vz_s */
    mulsd   %xmm6, %xmm5                /* rho_s*vz_s */
    mulsd   %xmm8, %xmm5                /* b*Us_zmom */
    addsd   %xmm5, %xmm4                /* a*U0_zmom + b*Us_zmom */
    movsd   %xmm15, %xmm5               /* DF_zmom */
    mulsd   %xmm9, %xmm5                /* theta*DF_zmom */
    subsd   %xmm5, %xmm4                /* mz_tilde */

    /* --- Energy --- */
    movsd   (%r12,%rbx,8), %xmm5        /* rho0 */
    movsd   32(%r12,%rbx,8), %xmm6      /* q0 */
    mulsd   %xmm6, %xmm5                /* rho0*q0 */
    mulsd   %xmm7, %xmm5                /* a*U0_energy */
    movsd   (%r13,%rbx,8), %xmm6        /* rho_s */
    movsd   32(%r13,%rbx,8), %xmm14     /* q_s */
    mulsd   %xmm14, %xmm6               /* rho_s*q_s */
    mulsd   %xmm8, %xmm6                /* b*Us_energy */
    addsd   %xmm6, %xmm5                /* a*U0_energy + b*Us_energy */
    movsd   %xmm0, %xmm6                /* DF_energy */
    mulsd   %xmm9, %xmm6                /* theta*DF_energy */
    subsd   %xmm6, %xmm5                /* E_tilde */

    /* Now we have:
       %xmm1 = rho_plus
       %xmm2 = mx_tilde
       %xmm3 = my_tilde
       %xmm4 = mz_tilde
       %xmm5 = E_tilde
    */

    /* Compute u+, q+ */
    divsd   %xmm1, %xmm2                /* ux_plus = mx_tilde / rho_plus */
    divsd   %xmm1, %xmm3                /* uy_plus */
    divsd   %xmm1, %xmm4                /* uz_plus */
    divsd   %xmm1, %xmm5                /* E_tilde / rho_plus */
    maxsd   %xmm12, %xmm5               /* q_plus = max(E_tilde/rho_plus, smalle) */

    /* k_plus = 0.5 * (ux^2 + uy^2 + uz^2) */
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6                /* ux^2 */
    movsd   %xmm3, %xmm0
    mulsd   %xmm3, %xmm0                /* uy^2 */
    addsd   %xmm0, %xmm6
    movsd   %xmm4, %xmm0
    mulsd   %xmm4, %xmm0                /* uz^2 */
    addsd   %xmm0, %xmm6
    mulsd   %xmm13, %xmm6               /* k_plus */

    /* e_plus = max(smalle, q_plus - k_plus) */
    movsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm0                /* q_plus - k_plus */
    maxsd   %xmm12, %xmm0               /* e_plus */

    /* Store updated state to s[i] */
    movsd   %xmm1, (%r13,%rbx,8)                /* rho+ */
    movsd   %xmm2, 8(%r13,%rbx,8)               /* ux+ */
    movsd   %xmm3, 16(%r13,%rbx,8)              /* uy+ */
    movsd   %xmm4, 24(%r13,%rbx,8)              /* uz+ */
    movsd   %xmm5, 32(%r13,%rbx,8)              /* q+ */
    movsd   %xmm0, 40(%r13,%rbx,8)              /* e+ */

    /* Next cell */
    incq    %rbx
    cmpq    %r15, %rbx
    jne     .Lloop

    /* Restore stack and registers */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_rkupdate, .-spark_rkupdate
