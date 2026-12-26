        .section .rodata
        .p2align 4
.LC_abs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_third:
        .double 0.333333333333333333333333333333
.LC_neg_sixth:
        .double -0.166666666666666666666666666667
.LC_five_sixth:
        .double 0.833333333333333333333333333333
.LC_seven_sixth:
        .double 1.166666666666666666666666666667
.LC_eleven_sixth:
        .double 1.833333333333333333333333333333
.LC_thirteen_twelfths:
        .double 1.083333333333333333333333333333
.LC_quarter:
        .double 0.25
.LC_three:
        .double 3.0
.LC_four:
        .double 4.0
.LC_eps:
        .double 1.0e-36
.LC_one:
        .double 1.0
.LC_gamma_01:
        .double 0.1
.LC_gamma_03:
        .double 0.3
.LC_gamma_06:
        .double 0.6

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4
spark_weno:
        # Arguments:
        #   rdi   = n
        #   rsi   = q
        #   rdx   = flat
        #   xmm0  = smalldens
        #   xmm1  = smallpres
        #   rcx   = qm
        #   r8    = qp
        #
        # Stack slots:
        #     0..40   P1,P2,P3,M1,M2,M3
        #    48..64   beta1,beta2,beta3
        #    72..88   t1,t2,t3, where tk = 1 + tau5/(betak+eps)
        #       96    sum of positive-side alpha weights
        #      104    sum of negative-side alpha weights
        #      112    tau5
        subq    $136, %rsp

        # Point at variable zero of cell zero.  The q pointer initially
        # points at cell -2, and each cell occupies 56 bytes.
        addq    $112, %rsi

.Lcell_loop:
        movq    %rsi, %r10             # q_i, variable zero
        xorl    %r11d, %r11d           # variable index

.Lvariable_loop:
        # xmm2..xmm6 = q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}
        movsd   -112(%r10), %xmm2
        movsd   -56(%r10), %xmm3
        movsd   0(%r10), %xmm4
        movsd   56(%r10), %xmm5
        movsd   112(%r10), %xmm6

        # P1 = (1/3)a - (7/6)b + (11/6)c
        movapd  %xmm2, %xmm7
        mulsd   .LC_third(%rip), %xmm7
        movapd  %xmm3, %xmm8
        mulsd   .LC_seven_sixth(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        mulsd   .LC_eleven_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 0(%rsp)

        # P2 = -(1/6)b + (5/6)c + (1/3)d
        movapd  %xmm3, %xmm7
        mulsd   .LC_neg_sixth(%rip), %xmm7
        movapd  %xmm4, %xmm8
        mulsd   .LC_five_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm5, %xmm8
        mulsd   .LC_third(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 8(%rsp)

        # P3 = (1/3)c + (5/6)d - (1/6)e
        movapd  %xmm4, %xmm7
        mulsd   .LC_third(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   .LC_five_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm6, %xmm8
        mulsd   .LC_neg_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 16(%rsp)

        # M1 = -(1/6)a + (5/6)b + (1/3)c
        movapd  %xmm2, %xmm7
        mulsd   .LC_neg_sixth(%rip), %xmm7
        movapd  %xmm3, %xmm8
        mulsd   .LC_five_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        mulsd   .LC_third(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 24(%rsp)

        # M2 = (1/3)b + (5/6)c - (1/6)d
        movapd  %xmm3, %xmm7
        mulsd   .LC_third(%rip), %xmm7
        movapd  %xmm4, %xmm8
        mulsd   .LC_five_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm5, %xmm8
        mulsd   .LC_neg_sixth(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 32(%rsp)

        # M3 = (11/6)c - (7/6)d + (1/3)e
        movapd  %xmm4, %xmm7
        mulsd   .LC_eleven_sixth(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   .LC_seven_sixth(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm6, %xmm8
        mulsd   .LC_third(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 40(%rsp)

        # beta1 = 13/12*(a-2b+c)^2 + 1/4*(a-4b+3c)^2
        movapd  %xmm2, %xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_thirteen_twelfths(%rip), %xmm7

        movapd  %xmm2, %xmm8
        movapd  %xmm3, %xmm9
        mulsd   .LC_four(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movapd  %xmm4, %xmm9
        mulsd   .LC_three(%rip), %xmm9
        addsd   %xmm9, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 48(%rsp)

        # beta2 = 13/12*(b-2c+d)^2 + 1/4*(b-d)^2
        movapd  %xmm3, %xmm7
        movapd  %xmm4, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_thirteen_twelfths(%rip), %xmm7

        movapd  %xmm3, %xmm8
        subsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 56(%rsp)

        # beta3 = 13/12*(c-2d+e)^2 + 1/4*(3c-4d+e)^2
        movapd  %xmm4, %xmm7
        movapd  %xmm5, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm6, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_thirteen_twelfths(%rip), %xmm7

        movapd  %xmm4, %xmm8
        mulsd   .LC_three(%rip), %xmm8
        movapd  %xmm5, %xmm9
        mulsd   .LC_four(%rip), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm6, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC_quarter(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 64(%rsp)

        # tau5 = abs(beta1-beta3)
        movsd   48(%rsp), %xmm7
        subsd   64(%rsp), %xmm7
        andpd   .LC_abs_mask(%rip), %xmm7
        movsd   %xmm7, 112(%rsp)

        # t1 = 1 + tau5/(beta1+eps)
        movsd   48(%rsp), %xmm8
        addsd   .LC_eps(%rip), %xmm8
        movsd   112(%rsp), %xmm9
        divsd   %xmm8, %xmm9
        addsd   .LC_one(%rip), %xmm9
        movsd   %xmm9, 72(%rsp)

        # t2 = 1 + tau5/(beta2+eps)
        movsd   56(%rsp), %xmm8
        addsd   .LC_eps(%rip), %xmm8
        movsd   112(%rsp), %xmm9
        divsd   %xmm8, %xmm9
        addsd   .LC_one(%rip), %xmm9
        movsd   %xmm9, 80(%rsp)

        # t3 = 1 + tau5/(beta3+eps)
        movsd   64(%rsp), %xmm8
        addsd   .LC_eps(%rip), %xmm8
        movsd   112(%rsp), %xmm9
        divsd   %xmm8, %xmm9
        addsd   .LC_one(%rip), %xmm9
        movsd   %xmm9, 88(%rsp)

        # Positive-side alpha sum: .1*t1 + .6*t2 + .3*t3
        movsd   72(%rsp), %xmm7
        mulsd   .LC_gamma_01(%rip), %xmm7
        movsd   80(%rsp), %xmm8
        mulsd   .LC_gamma_06(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   88(%rsp), %xmm8
        mulsd   .LC_gamma_03(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 96(%rsp)

        # Negative-side alpha sum: .3*t1 + .6*t2 + .1*t3
        movsd   72(%rsp), %xmm7
        mulsd   .LC_gamma_03(%rip), %xmm7
        movsd   80(%rsp), %xmm8
        mulsd   .LC_gamma_06(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   88(%rsp), %xmm8
        mulsd   .LC_gamma_01(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm7, 104(%rsp)

        # Reconstructed right face, before flattening:
        #   (.1*t1/sum+)*P1 + (.6*t2/sum+)*P2 + (.3*t3/sum+)*P3
        movsd   72(%rsp), %xmm7
        mulsd   .LC_gamma_01(%rip), %xmm7
        divsd   96(%rsp), %xmm7
        mulsd   0(%rsp), %xmm7

        movsd   80(%rsp), %xmm8
        mulsd   .LC_gamma_06(%rip), %xmm8
        divsd   96(%rsp), %xmm8
        mulsd   8(%rsp), %xmm8
        addsd   %xmm8, %xmm7

        movsd   88(%rsp), %xmm8
        mulsd   .LC_gamma_03(%rip), %xmm8
        divsd   96(%rsp), %xmm8
        mulsd   16(%rsp), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm7, %xmm10

        # Reconstructed left face, before flattening:
        #   (.3*t1/sum-)*M1 + (.6*t2/sum-)*M2 + (.1*t3/sum-)*M3
        movsd   72(%rsp), %xmm7
        mulsd   .LC_gamma_03(%rip), %xmm7
        divsd   104(%rsp), %xmm7
        mulsd   24(%rsp), %xmm7

        movsd   80(%rsp), %xmm8
        mulsd   .LC_gamma_06(%rip), %xmm8
        divsd   104(%rsp), %xmm8
        mulsd   32(%rsp), %xmm8
        addsd   %xmm8, %xmm7

        movsd   88(%rsp), %xmm8
        mulsd   .LC_gamma_01(%rip), %xmm8
        divsd   104(%rsp), %xmm8
        mulsd   40(%rsp), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm7, %xmm11

        # Apply flattening.  xmm8 = u+, xmm9 = u-.
        movsd   (%rdx), %xmm12          # f
        movsd   .LC_one(%rip), %xmm13
        subsd   %xmm12, %xmm13          # 1-f

        movapd  %xmm12, %xmm8
        mulsd   %xmm10, %xmm8
        movapd  %xmm13, %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm8

        movapd  %xmm12, %xmm9
        mulsd   %xmm11, %xmm9
        movapd  %xmm13, %xmm14
        mulsd   %xmm4, %xmm14
        addsd   %xmm14, %xmm9

        # If (u+ - q_i)*(q_i - u-) <= 0, replace both by q_i.
        movapd  %xmm8, %xmm10
        subsd   %xmm4, %xmm10
        movapd  %xmm4, %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm11, %xmm10
        xorpd   %xmm12, %xmm12
        ucomisd %xmm12, %xmm10
        ja      .Llimiter_done
        movapd  %xmm4, %xmm8
        movapd  %xmm4, %xmm9
.Llimiter_done:

        # Clamp density (variable 0) and pressure (variable 4).
        testq   %r11, %r11
        jne     .Lcheck_pressure
        maxsd   %xmm0, %xmm8
        maxsd   %xmm0, %xmm9
        jmp     .Lstore_values
.Lcheck_pressure:
        cmpq    $4, %r11
        jne     .Lstore_values
        maxsd   %xmm1, %xmm8
        maxsd   %xmm1, %xmm9

.Lstore_values:
        movsd   %xmm9, (%rcx,%r11,8)     # qm: left face
        movsd   %xmm8, (%r8,%r11,8)      # qp: right face

        addq    $8, %r10
        incq    %r11
        cmpq    $7, %r11
        jne     .Lvariable_loop

        # Advance to the next cell.
        addq    $56, %rsi
        addq    $8, %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jne     .Lcell_loop

        addq    $136, %rsp
        ret
        .size   spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
