        .text
        .p2align 4
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

spark_rkupdate:
        # Arguments:
        #   rdi   = n
        #   rsi   = s0
        #   rdx   = s
        #   rcx   = flux
        #   xmm0  = dt
        #   xmm1  = dx
        #   xmm2  = c1 (a)
        #   xmm3  = c2 (b)
        #   xmm4  = c3
        #   xmm5  = smalldens
        #   xmm6  = smalle
        #
        # Since -theta*DF = (c3*dt/dx) * (F^- - F^+), keep that
        # coefficient in xmm4 throughout the loop.
        mulsd   %xmm0, %xmm4
        divsd   %xmm1, %xmm4

        movsd   .LC_half(%rip), %xmm11

        .p2align 4
.Lcell_loop:
        # xmm7 = rho^0, xmm8 = rho^s.
        movsd   0(%rsi), %xmm7
        movsd   0(%rdx), %xmm8

        # Updated density.
        movapd  %xmm7, %xmm9
        mulsd   %xmm2, %xmm9          # a * rho^0
        movapd  %xmm8, %xmm0
        mulsd   %xmm3, %xmm0          # b * rho^s
        addsd   %xmm0, %xmm9

        movsd   0(%rcx), %xmm0
        subsd   40(%rcx), %xmm0       # mass flux: F^- - F^+
        mulsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm9

        maxsd   %xmm5, %xmm9          # rho+ = max(rho~, smalldens)
        movsd   %xmm9, 0(%rdx)

        # Updated x-velocity.
        movsd   8(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        mulsd   %xmm2, %xmm0          # a * rho^0 * vx^0
        movsd   8(%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        mulsd   %xmm3, %xmm1          # b * rho^s * vx^s
        addsd   %xmm1, %xmm0

        movsd   8(%rcx), %xmm1
        subsd   48(%rcx), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0

        divsd   %xmm9, %xmm0
        movapd  %xmm0, %xmm12         # Save ux+ for the kinetic energy.
        movsd   %xmm0, 8(%rdx)

        # Updated y-velocity.
        movsd   16(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        mulsd   %xmm2, %xmm0
        movsd   16(%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0

        movsd   16(%rcx), %xmm1
        subsd   56(%rcx), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0

        divsd   %xmm9, %xmm0
        movapd  %xmm0, %xmm13         # Save uy+.
        movsd   %xmm0, 16(%rdx)

        # Updated z-velocity.
        movsd   24(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        mulsd   %xmm2, %xmm0
        movsd   24(%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        mulsd   %xmm3, %xmm1
        addsd   %xmm1, %xmm0

        movsd   24(%rcx), %xmm1
        subsd   64(%rcx), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0

        divsd   %xmm9, %xmm0
        movapd  %xmm0, %xmm14         # Save uz+.
        movsd   %xmm0, 24(%rdx)

        # Updated total energy per unit mass.
        movsd   32(%rsi), %xmm0
        mulsd   %xmm7, %xmm0
        mulsd   %xmm2, %xmm0          # a * rho^0 * q^0
        movsd   32(%rdx), %xmm1
        mulsd   %xmm8, %xmm1
        mulsd   %xmm3, %xmm1          # b * rho^s * q^s
        addsd   %xmm1, %xmm0

        movsd   32(%rcx), %xmm1
        subsd   72(%rcx), %xmm1
        mulsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm0

        divsd   %xmm9, %xmm0
        maxsd   %xmm6, %xmm0          # q+ = max(smalle, E~/rho+)
        movapd  %xmm0, %xmm10
        movsd   %xmm0, 32(%rdx)

        # k+ = 0.5 * (ux+^2 + uy+^2 + uz+^2).
        movapd  %xmm12, %xmm0
        mulsd   %xmm12, %xmm0
        movapd  %xmm13, %xmm1
        mulsd   %xmm13, %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm14, %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm11, %xmm0

        # e+ = max(smalle, q+ - k+).
        movapd  %xmm10, %xmm1
        subsd   %xmm0, %xmm1
        maxsd   %xmm6, %xmm1
        movsd   %xmm1, 40(%rdx)

        # Advance by one cell and one flux face.
        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jne     .Lcell_loop

        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 3
.LC_half:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
