# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# Arguments:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
spark_rkupdate:
        mulsd   %xmm4, %xmm0            # xmm0 = theta = c3 * dt
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lloop:
        movsd   (%rsi), %xmm7           # r0
        movsd   (%rdx), %xmm8           # rs

        # density
        movsd   (%rcx), %xmm9
        subsd   40(%rcx), %xmm9         # Fm - Fp
        divsd   %xmm1, %xmm9
        mulsd   %xmm0, %xmm9            # theta * (-DF)
        movapd  %xmm7, %xmm10
        mulsd   %xmm2, %xmm10           # a * r0
        movapd  %xmm8, %xmm11
        mulsd   %xmm3, %xmm11           # b * rs
        addsd   %xmm11, %xmm10
        addsd   %xmm9, %xmm10           # rho~
        maxsd   %xmm5, %xmm10           # rho+ = max(rho~, smalldens)

        # x-momentum -> ux in xmm13
        movsd   8(%rsi), %xmm13
        mulsd   %xmm7, %xmm13
        mulsd   %xmm2, %xmm13
        movsd   8(%rdx), %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm13
        movsd   8(%rcx), %xmm12
        subsd   48(%rcx), %xmm12
        divsd   %xmm1, %xmm12
        mulsd   %xmm0, %xmm12
        addsd   %xmm12, %xmm13
        divsd   %xmm10, %xmm13

        # y-momentum -> uy in xmm14
        movsd   16(%rsi), %xmm14
        mulsd   %xmm7, %xmm14
        mulsd   %xmm2, %xmm14
        movsd   16(%rdx), %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm14
        movsd   16(%rcx), %xmm12
        subsd   56(%rcx), %xmm12
        divsd   %xmm1, %xmm12
        mulsd   %xmm0, %xmm12
        addsd   %xmm12, %xmm14
        divsd   %xmm10, %xmm14

        # z-momentum -> uz in xmm15
        movsd   24(%rsi), %xmm15
        mulsd   %xmm7, %xmm15
        mulsd   %xmm2, %xmm15
        movsd   24(%rdx), %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm15
        movsd   24(%rcx), %xmm12
        subsd   64(%rcx), %xmm12
        divsd   %xmm1, %xmm12
        mulsd   %xmm0, %xmm12
        addsd   %xmm12, %xmm15
        divsd   %xmm10, %xmm15

        # energy -> q+ in xmm4
        movsd   32(%rsi), %xmm11
        mulsd   %xmm7, %xmm11
        mulsd   %xmm2, %xmm11
        movsd   32(%rdx), %xmm12
        mulsd   %xmm8, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   32(%rcx), %xmm12
        subsd   72(%rcx), %xmm12
        divsd   %xmm1, %xmm12
        mulsd   %xmm0, %xmm12
        addsd   %xmm12, %xmm11
        divsd   %xmm10, %xmm11          # E~ / rho+
        movapd  %xmm6, %xmm4
        maxsd   %xmm11, %xmm4           # q+ = max(emin, E~/rho+)

        # kinetic energy k+ = 0.5*(ux^2+uy^2+uz^2)
        movapd  %xmm13, %xmm9
        mulsd   %xmm13, %xmm9
        movapd  %xmm14, %xmm12
        mulsd   %xmm14, %xmm12
        addsd   %xmm12, %xmm9
        movapd  %xmm15, %xmm12
        mulsd   %xmm15, %xmm12
        addsd   %xmm12, %xmm9
        mulsd   .Lhalf(%rip), %xmm9

        movapd  %xmm4, %xmm11
        subsd   %xmm9, %xmm11           # q+ - k+
        movapd  %xmm6, %xmm12
        maxsd   %xmm11, %xmm12          # e+ = max(emin, q+ - k+)

        # store results
        movsd   %xmm10, (%rdx)
        movsd   %xmm13, 8(%rdx)
        movsd   %xmm14, 16(%rdx)
        movsd   %xmm15, 24(%rdx)
        movsd   %xmm4, 32(%rdx)
        movsd   %xmm12, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
