	.section .rodata
	.p2align 3
.Lc_third:
	.double 0.333333333333333333333333333333
.Lc_one_sixth:
	.double 0.166666666666666666666666666667
.Lc_five_sixth:
	.double 0.833333333333333333333333333333
.Lc_seven_sixth:
	.double 1.16666666666666666666666666667
.Lc_eleven_sixth:
	.double 1.83333333333333333333333333333
.Lc_thirteen_twelfths:
	.double 1.08333333333333333333333333333
.Lc_quarter:
	.double 0.25
.Lc_one:
	.double 1.0
.Lc_eps:
	.double 1.0e-36
.Lc_gamma_01:
	.double 0.1
.Lc_gamma_03:
	.double 0.3
.Lc_gamma_06:
	.double 0.6

	.p2align 4
.Labs_mask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	# Local storage: small thresholds and the temporary right-face value.
	subq $40, %rsp
	movsd %xmm0, 0(%rsp)          # smalldens
	movsd %xmm1, 8(%rsp)          # smallpres

	movq %rcx, %r11               # original qm pointer
	leaq 112(%rsi), %r10          # q cell 0 (two guard cells precede it)
	movq %r8, %rsi                # original qp pointer
	movq %rdi, %r9                # number of cells remaining

.Lcell_loop:
	xorl %eax, %eax               # variable number, 0 through 6

.Lvariable_loop:
	# xmm2 ... xmm6 = q_{i-2}, q_{i-1}, q_i, q_{i+1}, q_{i+2}.
	movsd -112(%r10,%rax,8), %xmm2
	movsd  -56(%r10,%rax,8), %xmm3
	movsd    0(%r10,%rax,8), %xmm4
	movsd   56(%r10,%rax,8), %xmm5
	movsd  112(%r10,%rax,8), %xmm6

	# beta1 = 13/12*(a-2*b+c)^2 + 1/4*(a-4*b+3*c)^2.
	movapd %xmm3, %xmm7
	addsd %xmm7, %xmm7
	movapd %xmm2, %xmm8
	subsd %xmm7, %xmm8
	addsd %xmm4, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .Lc_thirteen_twelfths(%rip), %xmm8

	movapd %xmm3, %xmm9
	addsd %xmm9, %xmm9
	addsd %xmm9, %xmm9             # 4*b
	movapd %xmm2, %xmm10
	subsd %xmm9, %xmm10
	movapd %xmm4, %xmm9
	addsd %xmm4, %xmm9
	addsd %xmm4, %xmm9             # 3*c
	addsd %xmm9, %xmm10
	mulsd %xmm10, %xmm10
	mulsd .Lc_quarter(%rip), %xmm10
	addsd %xmm10, %xmm8
	movapd %xmm8, %xmm12           # beta1

	# beta2 = 13/12*(b-2*c+d)^2 + 1/4*(b-d)^2.
	movapd %xmm4, %xmm7
	addsd %xmm7, %xmm7
	movapd %xmm3, %xmm8
	subsd %xmm7, %xmm8
	addsd %xmm5, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .Lc_thirteen_twelfths(%rip), %xmm8

	movapd %xmm3, %xmm9
	subsd %xmm5, %xmm9
	mulsd %xmm9, %xmm9
	mulsd .Lc_quarter(%rip), %xmm9
	addsd %xmm9, %xmm8
	movapd %xmm8, %xmm13           # beta2

	# beta3 = 13/12*(c-2*d+e)^2 + 1/4*(3*c-4*d+e)^2.
	movapd %xmm5, %xmm7
	addsd %xmm7, %xmm7
	movapd %xmm4, %xmm8
	subsd %xmm7, %xmm8
	addsd %xmm6, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .Lc_thirteen_twelfths(%rip), %xmm8

	movapd %xmm4, %xmm9
	addsd %xmm4, %xmm9
	addsd %xmm4, %xmm9             # 3*c
	movapd %xmm5, %xmm10
	addsd %xmm10, %xmm10
	addsd %xmm10, %xmm10           # 4*d
	subsd %xmm10, %xmm9
	addsd %xmm6, %xmm9
	mulsd %xmm9, %xmm9
	mulsd .Lc_quarter(%rip), %xmm9
	addsd %xmm9, %xmm8
	movapd %xmm8, %xmm14           # beta3

	# tau5 = abs(beta1-beta3).
	movapd %xmm12, %xmm15
	subsd %xmm14, %xmm15
	andpd .Labs_mask(%rip), %xmm15

	# Right-face alpha weights, with gamma+ = (0.1, 0.6, 0.3).
	movapd %xmm15, %xmm7
	movapd %xmm12, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm7
	addsd .Lc_one(%rip), %xmm7
	mulsd .Lc_gamma_01(%rip), %xmm7

	movapd %xmm15, %xmm8
	movapd %xmm13, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm8
	addsd .Lc_one(%rip), %xmm8
	mulsd .Lc_gamma_06(%rip), %xmm8

	movapd %xmm15, %xmm9
	movapd %xmm14, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm9
	addsd .Lc_one(%rip), %xmm9
	mulsd .Lc_gamma_03(%rip), %xmm9

	movapd %xmm7, %xmm10
	addsd %xmm8, %xmm10
	addsd %xmm9, %xmm10
	divsd %xmm10, %xmm7            # omega+_1
	divsd %xmm10, %xmm8            # omega+_2
	divsd %xmm10, %xmm9            # omega+_3

	# P1 = a/3 - 7*b/6 + 11*c/6.
	movapd %xmm2, %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movapd %xmm3, %xmm1
	mulsd .Lc_seven_sixth(%rip), %xmm1
	subsd %xmm1, %xmm0
	movapd %xmm4, %xmm1
	mulsd .Lc_eleven_sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd %xmm7, %xmm0
	movapd %xmm0, %xmm11

	# P2 = -b/6 + 5*c/6 + d/3.
	movapd %xmm3, %xmm0
	mulsd .Lc_one_sixth(%rip), %xmm0
	movapd %xmm4, %xmm1
	mulsd .Lc_five_sixth(%rip), %xmm1
	subsd %xmm0, %xmm1
	movapd %xmm5, %xmm0
	mulsd .Lc_third(%rip), %xmm0
	addsd %xmm0, %xmm1
	mulsd %xmm8, %xmm1
	addsd %xmm1, %xmm11

	# P3 = c/3 + 5*d/6 - e/6.
	movapd %xmm4, %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movapd %xmm5, %xmm1
	mulsd .Lc_five_sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movapd %xmm6, %xmm1
	mulsd .Lc_one_sixth(%rip), %xmm1
	subsd %xmm1, %xmm0
	mulsd %xmm9, %xmm0
	addsd %xmm0, %xmm11
	movsd %xmm11, 16(%rsp)         # weighted right-face reconstruction

	# Left-face alpha weights, with gamma- = (0.3, 0.6, 0.1).
	movapd %xmm15, %xmm7
	movapd %xmm12, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm7
	addsd .Lc_one(%rip), %xmm7
	mulsd .Lc_gamma_03(%rip), %xmm7

	movapd %xmm15, %xmm8
	movapd %xmm13, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm8
	addsd .Lc_one(%rip), %xmm8
	mulsd .Lc_gamma_06(%rip), %xmm8

	movapd %xmm15, %xmm9
	movapd %xmm14, %xmm0
	addsd .Lc_eps(%rip), %xmm0
	divsd %xmm0, %xmm9
	addsd .Lc_one(%rip), %xmm9
	mulsd .Lc_gamma_01(%rip), %xmm9

	movapd %xmm7, %xmm10
	addsd %xmm8, %xmm10
	addsd %xmm9, %xmm10
	divsd %xmm10, %xmm7            # omega-_1
	divsd %xmm10, %xmm8            # omega-_2
	divsd %xmm10, %xmm9            # omega-_3

	# M1 = -a/6 + 5*b/6 + c/3.
	movapd %xmm2, %xmm0
	mulsd .Lc_one_sixth(%rip), %xmm0
	movapd %xmm3, %xmm1
	mulsd .Lc_five_sixth(%rip), %xmm1
	subsd %xmm0, %xmm1
	movapd %xmm4, %xmm0
	mulsd .Lc_third(%rip), %xmm0
	addsd %xmm0, %xmm1
	mulsd %xmm7, %xmm1
	movapd %xmm1, %xmm11

	# M2 = b/3 + 5*c/6 - d/6.
	movapd %xmm3, %xmm0
	mulsd .Lc_third(%rip), %xmm0
	movapd %xmm4, %xmm1
	mulsd .Lc_five_sixth(%rip), %xmm1
	addsd %xmm1, %xmm0
	movapd %xmm5, %xmm1
	mulsd .Lc_one_sixth(%rip), %xmm1
	subsd %xmm1, %xmm0
	mulsd %xmm8, %xmm0
	addsd %xmm0, %xmm11

	# M3 = 11*c/6 - 7*d/6 + e/3.
	movapd %xmm4, %xmm0
	mulsd .Lc_eleven_sixth(%rip), %xmm0
	movapd %xmm5, %xmm1
	mulsd .Lc_seven_sixth(%rip), %xmm1
	subsd %xmm1, %xmm0
	movapd %xmm6, %xmm1
	mulsd .Lc_third(%rip), %xmm1
	addsd %xmm1, %xmm0
	mulsd %xmm9, %xmm0
	addsd %xmm0, %xmm11            # weighted left-face reconstruction

	# Blend with the cell-centered value using f = flat[i].
	movsd (%rdx), %xmm7
	movsd .Lc_one(%rip), %xmm8
	subsd %xmm7, %xmm8             # 1-f
	movapd %xmm4, %xmm9
	mulsd %xmm8, %xmm9             # (1-f)*q_i

	movsd 16(%rsp), %xmm10
	mulsd %xmm7, %xmm10
	addsd %xmm9, %xmm10            # u+
	mulsd %xmm7, %xmm11
	addsd %xmm9, %xmm11            # u-

	# If (u+ - q_i)*(q_i - u-) <= 0, use q_i on both faces.
	movapd %xmm10, %xmm0
	subsd %xmm4, %xmm0
	movapd %xmm4, %xmm1
	subsd %xmm11, %xmm1
	mulsd %xmm1, %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Lkeep_face_values
	movapd %xmm4, %xmm10
	movapd %xmm4, %xmm11

.Lkeep_face_values:
	movsd %xmm10, (%r8,%rax,8)     # qp: right face, u+
	movsd %xmm11, (%rcx,%rax,8)    # qm: left face,  u-

	incq %rax
	cmpq $7, %rax
	jne .Lvariable_loop

	addq $56, %r10
	addq $56, %rcx
	addq $56, %r8
	addq $8, %rdx
	decq %r9
	jnz .Lcell_loop

	# Apply the density and pressure floors to both output arrays.
	movq %rdi, %r9
.Lclamp_loop:
	movsd (%r11), %xmm0
	maxsd 0(%rsp), %xmm0
	movsd %xmm0, (%r11)

	movsd (%rsi), %xmm0
	maxsd 0(%rsp), %xmm0
	movsd %xmm0, (%rsi)

	movsd 32(%r11), %xmm0
	maxsd 8(%rsp), %xmm0
	movsd %xmm0, 32(%r11)

	movsd 32(%rsi), %xmm0
	maxsd 8(%rsp), %xmm0
	movsd %xmm0, 32(%rsi)

	addq $56, %r11
	addq $56, %rsi
	decq %r9
	jnz .Lclamp_loop

	addq $40, %rsp
	ret
	.size spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
