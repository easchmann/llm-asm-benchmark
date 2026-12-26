        .text
        .globl  spark_weno
        .type   spark_weno, @function

spark_weno:
        # Arguments:
        #   rdi  = n
        #   rsi  = q
        #   rdx  = flat
        #   xmm0 = smalldens
        #   xmm1 = smallpres
        #   rcx  = qm
        #   r8   = qp
        subq    $16, %rsp
        movsd   %xmm0, (%rsp)
        movsd   %xmm1, 8(%rsp)

        # r9 points at s0 (cell i-2). Output pointers advance by one cell.
        movq    %rsi, %r9
        movq    %rcx, %r10
        movq    %r8, %r11

.Lcell_loop:
        movsd   (%rdx), %xmm15           # flat[i]
        movsd   .LC_one(%rip), %xmm9
        subsd   %xmm15, %xmm9            # 1 - flat[i]

        xorl    %eax, %eax               # variable number, 0 through 6

.Lvariable_loop:
        # Load the five-point stencil.
        movsd   0(%r9,%rax,8), %xmm2      # s0
        movsd   56(%r9,%rax,8), %xmm3     # s1
        movsd   112(%r9,%rax,8), %xmm4    # s2
        movsd   168(%r9,%rax,8), %xmm5    # s3
        movsd   224(%r9,%rax,8), %xmm6    # s4

        # b1 = 13/12*(s0-2*s1+s2)^2
        #      + 1/4*(s0-4*s1+3*s2)^2
        movsd   %xmm2, %xmm0
        movsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm0
        addsd   %xmm4, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC_thirteen_twelfths(%rip), %xmm0

        movsd   %xmm2, %xmm1
        movsd   %xmm3, %xmm7
        mulsd   .LC_four(%rip), %xmm7
        subsd   %xmm7, %xmm1
        movsd   %xmm4, %xmm7
        mulsd   .LC_three(%rip), %xmm7
        addsd   %xmm7, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, %xmm11            # b1

        # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
        movsd   %xmm3, %xmm0
        movsd   %xmm4, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm0
        addsd   %xmm5, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC_thirteen_twelfths(%rip), %xmm0

        movsd   %xmm3, %xmm1
        subsd   %xmm5, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, %xmm12            # b2

        # b3 = 13/12*(s2-2*s3+s4)^2
        #      + 1/4*(3*s2-4*s3+s4)^2
        movsd   %xmm4, %xmm0
        movsd   %xmm5, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm0
        addsd   %xmm6, %xmm0
        mulsd   %xmm0, %xmm0
        mulsd   .LC_thirteen_twelfths(%rip), %xmm0

        movsd   %xmm4, %xmm1
        mulsd   .LC_three(%rip), %xmm1
        movsd   %xmm5, %xmm7
        mulsd   .LC_four(%rip), %xmm7
        subsd   %xmm7, %xmm1
        addsd   %xmm6, %xmm1
        mulsd   %xmm1, %xmm1
        mulsd   .LC_quarter(%rip), %xmm1
        addsd   %xmm1, %xmm0
        movsd   %xmm0, %xmm13            # b3

        # tau = abs(b1-b3)
        movsd   %xmm11, %xmm10
        subsd   %xmm13, %xmm10
        andpd   .LC_abs_mask(%rip), %xmm10

        # Store the base weights:
        #   xmm11 = 0.1*c1
        #   xmm12 = 0.6*c2
        #   xmm13 = 0.1*c3
        movsd   %xmm10, %xmm0
        movsd   %xmm11, %xmm1
        addsd   .LC_epsilon(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .LC_one(%rip), %xmm0
        mulsd   .LC_one_tenth(%rip), %xmm0
        movsd   %xmm0, %xmm11

        movsd   %xmm10, %xmm0
        movsd   %xmm12, %xmm1
        addsd   .LC_epsilon(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .LC_one(%rip), %xmm0
        mulsd   .LC_six_tenths(%rip), %xmm0
        movsd   %xmm0, %xmm12

        movsd   %xmm10, %xmm0
        movsd   %xmm13, %xmm1
        addsd   .LC_epsilon(%rip), %xmm1
        divsd   %xmm1, %xmm0
        addsd   .LC_one(%rip), %xmm0
        mulsd   .LC_one_tenth(%rip), %xmm0
        movsd   %xmm0, %xmm13

        # Right-face weight sum: 0.1*c1 + 0.6*c2 + 0.3*c3.
        movsd   %xmm13, %xmm14
        mulsd   .LC_three(%rip), %xmm14
        addsd   %xmm12, %xmm14
        addsd   %xmm11, %xmm14

        # Left-face weight sum: 0.3*c1 + 0.6*c2 + 0.1*c3.
        # This is distinct from the right-face sum.
        movsd   %xmm11, %xmm10
        mulsd   .LC_three(%rip), %xmm10
        addsd   %xmm12, %xmm10
        addsd   %xmm13, %xmm10

        # Right candidate 1: (2*s0 - 7*s1 + 11*s2)/6.
        movsd   %xmm2, %xmm0
        addsd   %xmm0, %xmm0
        movsd   %xmm3, %xmm1
        mulsd   .LC_seven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm4, %xmm1
        mulsd   .LC_eleven(%rip), %xmm1
        addsd   %xmm1, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        mulsd   %xmm11, %xmm0
        movsd   %xmm0, %xmm7             # right numerator

        # Right candidate 2: (-s1 + 5*s2 + 2*s3)/6.
        movsd   %xmm4, %xmm0
        mulsd   .LC_five(%rip), %xmm0
        movsd   %xmm5, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm3, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   %xmm0, %xmm7

        # Right candidate 3: (2*s2 + 5*s3 - s4)/6.
        movsd   %xmm4, %xmm0
        addsd   %xmm0, %xmm0
        movsd   %xmm5, %xmm1
        mulsd   .LC_five(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm6, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        movsd   %xmm13, %xmm1
        mulsd   .LC_three(%rip), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   %xmm0, %xmm7
        divsd   %xmm14, %xmm7            # right-face WENO value

        # Left candidate 1: (-s0 + 5*s1 + 2*s2)/6.
        movsd   %xmm3, %xmm0
        mulsd   .LC_five(%rip), %xmm0
        movsd   %xmm4, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm2, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        movsd   %xmm11, %xmm1
        mulsd   .LC_three(%rip), %xmm1
        mulsd   %xmm1, %xmm0
        movsd   %xmm0, %xmm8             # left numerator

        # Left candidate 2: (2*s1 + 5*s2 - s3)/6.
        movsd   %xmm3, %xmm0
        addsd   %xmm0, %xmm0
        movsd   %xmm4, %xmm1
        mulsd   .LC_five(%rip), %xmm1
        addsd   %xmm1, %xmm0
        subsd   %xmm5, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        mulsd   %xmm12, %xmm0
        addsd   %xmm0, %xmm8

        # Left candidate 3: (11*s2 - 7*s3 + 2*s4)/6.
        movsd   %xmm4, %xmm0
        mulsd   .LC_eleven(%rip), %xmm0
        movsd   %xmm5, %xmm1
        mulsd   .LC_seven(%rip), %xmm1
        subsd   %xmm1, %xmm0
        movsd   %xmm6, %xmm1
        addsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   .LC_one_sixth(%rip), %xmm0
        mulsd   %xmm13, %xmm0
        addsd   %xmm0, %xmm8
        divsd   %xmm10, %xmm8            # left-face WENO value

        # Mix both faces with the cell value.
        mulsd   %xmm15, %xmm7
        movsd   %xmm4, %xmm0
        mulsd   %xmm9, %xmm0
        addsd   %xmm0, %xmm7

        mulsd   %xmm15, %xmm8
        movsd   %xmm4, %xmm0
        mulsd   %xmm9, %xmm0
        addsd   %xmm0, %xmm8

        # Test (right-s2)*(s2-left) <= 0.
        movsd   %xmm7, %xmm0
        subsd   %xmm4, %xmm0
        movsd   %xmm4, %xmm1
        subsd   %xmm8, %xmm1
        mulsd   %xmm1, %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Luse_cell_value

        # qm receives the left-face value; qp receives the right-face value.
        movsd   %xmm8, (%r10,%rax,8)
        movsd   %xmm7, (%r11,%rax,8)
        jmp     .Lvariable_done

.Luse_cell_value:
        movsd   %xmm4, (%r10,%rax,8)
        movsd   %xmm4, (%r11,%rax,8)

.Lvariable_done:
        incq    %rax
        cmpq    $7, %rax
        jb      .Lvariable_loop

        # Apply the density and pressure floors after all seven variables.
        movsd   (%rsp), %xmm0
        maxsd   (%r10), %xmm0
        movsd   %xmm0, (%r10)
        movsd   (%rsp), %xmm0
        maxsd   (%r11), %xmm0
        movsd   %xmm0, (%r11)

        movsd   8(%rsp), %xmm0
        maxsd   32(%r10), %xmm0
        movsd   %xmm0, 32(%r10)
        movsd   8(%rsp), %xmm0
        maxsd   32(%r11), %xmm0
        movsd   %xmm0, 32(%r11)

        addq    $56, %r9
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lcell_loop

        addq    $16, %rsp
        ret

        .size spark_weno, .-spark_weno

        .section .rodata
        .p2align 3
.LC_one:
        .double 1.0
.LC_three:
        .double 3.0
.LC_four:
        .double 4.0
.LC_five:
        .double 5.0
.LC_seven:
        .double 7.0
.LC_eleven:
        .double 11.0
.LC_quarter:
        .double 0.25
.LC_one_tenth:
        .double 0.1
.LC_six_tenths:
        .double 0.6
.LC_one_sixth:
        .double 0.166666666666666666666666666666666667
.LC_thirteen_twelfths:
        .double 1.083333333333333333333333333333333333
.LC_epsilon:
        .double 1.0e-36

        .p2align 4
.LC_abs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
