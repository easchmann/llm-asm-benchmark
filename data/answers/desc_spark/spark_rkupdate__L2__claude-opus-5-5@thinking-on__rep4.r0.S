# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
# xmm5 = smalldens, xmm6 = smalle

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        mulsd   %xmm0, %xmm4            # theta = c3 * dt
        movsd   .Lhalf(%rip), %xmm7     # 0.5

# Conservative component: dst = a*(rho0*s0[v]) + b*(rhos*s[v]) + theta*(-DF_w)
.macro COMP v, w, dst
        movsd   8*\v(%rsi), \dst
        mulsd   %xmm8, \dst
        mulsd   %xmm2, \dst
        movsd   8*\v(%rdx), %xmm12
        mulsd   %xmm9, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, \dst
        movsd   8*\w(%rcx), %xmm12
        subsd   8*(5+\w)(%rcx), %xmm12  # Fm - Fp = -(Fp - Fm)
        divsd   %xmm1, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, \dst
.endm

.Lloop:
        movsd   (%rsi), %xmm8           # rho0
        movsd   (%rdx), %xmm9           # rhos

        # density
        movsd   %xmm8, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm9, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm10
        movsd   (%rcx), %xmm12
        subsd   40(%rcx), %xmm12
        divsd   %xmm1, %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm10
        maxsd   %xmm5, %xmm10           # rho+ = max(rho~, smalldens)

        # momentum and energy (all reads of s happen before writes)
        COMP    1, 1, %xmm13
        COMP    2, 2, %xmm14
        COMP    3, 3, %xmm15
        COMP    4, 4, %xmm11

        divsd   %xmm10, %xmm13          # ux
        divsd   %xmm10, %xmm14          # uy
        divsd   %xmm10, %xmm15          # uz
        divsd   %xmm10, %xmm11          # E~/rho+
        maxsd   %xmm6, %xmm11           # q+ = max(smalle, E~/rho+)

        # k = 0.5*(ux^2 + uy^2 + uz^2)
        movsd   %xmm13, %xmm12
        mulsd   %xmm13, %xmm12
        movsd   %xmm14, %xmm0
        mulsd   %xmm14, %xmm0
        addsd   %xmm0, %xmm12
        movsd   %xmm15, %xmm0
        mulsd   %xmm15, %xmm0
        addsd   %xmm0, %xmm12
        mulsd   %xmm7, %xmm12

        movsd   %xmm11, %xmm0
        subsd   %xmm12, %xmm0
        maxsd   %xmm6, %xmm0            # e+ = max(smalle, q+ - k+)

        movsd   %xmm10, (%rdx)
        movsd   %xmm13, 8(%rdx)
        movsd   %xmm14, 16(%rdx)
        movsd   %xmm15, 24(%rdx)
        movsd   %xmm11, 32(%rdx)
        movsd   %xmm0, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
