	.section .rodata
	.p2align 4
.L_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0
.L_c13_12:
	.double	1.0833333333333333
.L_c_quarter:
	.double	0.25
.L_c_eps:
	.double	1.0e-36
.L_c_one:
	.double	1.0
.L_c_0_1:
	.double	0.1
.L_c_0_3:
	.double	0.3
.L_c_0_6:
	.double	0.6
.L_c_2_6:
	.double	0.3333333333333333
.L_c_m7_6:
	.double	-1.1666666666666667
.L_c_11_6:
	.double	1.8333333333333333
.L_c_m1_6:
	.double	-0.16666666666666666
.L_c_5_6:
	.double	0.8333333333333334

	.text
	.p2align 4
	.globl	spark_weno
	.type	spark_weno, @function
spark_weno:
	# Preserve the two scalar arguments while xmm0/xmm1 are reused.
	movapd	%xmm0, %xmm14		# smalldens
	movapd	%xmm1, %xmm15		# smallpres

	# rdi = number of cells remaining
	# rsi = q + 56*i + 8*v
	# rdx = flat + i
	# rcx = qm + 56*i + 8*v
	# r8  = qp + 56*i + 8*v

.L_cell:
	movsd	(%rdx), %xmm13		# f = flat[i]
	movl	$7, %r9d

.L_variable:
	movsd	0(%rsi), %xmm2		# s0
	movsd	56(%rsi), %xmm3		# s1
	movsd	112(%rsi), %xmm4	# s2
	movsd	168(%rsi), %xmm5	# s3
	movsd	224(%rsi), %xmm6	# s4

	# b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2
	movapd	%xmm3, %xmm10
	addsd	%xmm10, %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm4, %xmm11		# t

	movapd	%xmm3, %xmm10
	addsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm10		# 4*s1
	movapd	%xmm2, %xmm12
	subsd	%xmm10, %xmm12
	movapd	%xmm4, %xmm10
	addsd	%xmm4, %xmm10
	addsd	%xmm4, %xmm10		# 3*s2
	addsd	%xmm10, %xmm12		# u

	movapd	%xmm11, %xmm7
	mulsd	%xmm11, %xmm7
	mulsd	.L_c13_12(%rip), %xmm7
	movapd	%xmm12, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.L_c_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm7		# b1

	# b2: t = s1 - 2*s2 + s3, u = s1 - s3
	movapd	%xmm4, %xmm10
	addsd	%xmm10, %xmm10
	movapd	%xmm3, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm5, %xmm11		# t
	movapd	%xmm3, %xmm12
	subsd	%xmm5, %xmm12		# u

	movapd	%xmm11, %xmm8
	mulsd	%xmm11, %xmm8
	mulsd	.L_c13_12(%rip), %xmm8
	movapd	%xmm12, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.L_c_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm8		# b2

	# b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4
	movapd	%xmm5, %xmm10
	addsd	%xmm10, %xmm10
	movapd	%xmm4, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm6, %xmm11		# t

	movapd	%xmm5, %xmm10
	addsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm10		# 4*s3
	movapd	%xmm4, %xmm12
	addsd	%xmm4, %xmm12
	addsd	%xmm4, %xmm12		# 3*s2
	subsd	%xmm10, %xmm12
	addsd	%xmm6, %xmm12		# u

	movapd	%xmm11, %xmm9
	mulsd	%xmm11, %xmm9
	mulsd	.L_c13_12(%rip), %xmm9
	movapd	%xmm12, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.L_c_quarter(%rip), %xmm10
	addsd	%xmm10, %xmm9		# b3

	# tau = abs(b1 - b3)
	movapd	%xmm7, %xmm12
	subsd	%xmm9, %xmm12
	andpd	.L_abs_mask(%rip), %xmm12

	# b1 = 1 + tau/(b1 + 1e-36)
	movapd	%xmm7, %xmm11
	addsd	.L_c_eps(%rip), %xmm11
	movapd	%xmm12, %xmm10
	divsd	%xmm11, %xmm10
	addsd	.L_c_one(%rip), %xmm10
	movapd	%xmm10, %xmm7

	# b2 = 1 + tau/(b2 + 1e-36)
	movapd	%xmm8, %xmm11
	addsd	.L_c_eps(%rip), %xmm11
	movapd	%xmm12, %xmm10
	divsd	%xmm11, %xmm10
	addsd	.L_c_one(%rip), %xmm10
	movapd	%xmm10, %xmm8

	# b3 = 1 + tau/(b3 + 1e-36)
	movapd	%xmm9, %xmm11
	addsd	.L_c_eps(%rip), %xmm11
	movapd	%xmm12, %xmm10
	divsd	%xmm11, %xmm10
	addsd	.L_c_one(%rip), %xmm10
	movapd	%xmm10, %xmm9

	# inv = 1 / (0.1*b1 + 0.6*b2 + 0.3*b3)
	movapd	%xmm7, %xmm10
	mulsd	.L_c_0_1(%rip), %xmm10
	movapd	%xmm8, %xmm11
	mulsd	.L_c_0_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm9, %xmm11
	mulsd	.L_c_0_3(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movsd	.L_c_one(%rip), %xmm12
	divsd	%xmm10, %xmm12

	# First up polynomial:
	# (2/6)*s0 - (7/6)*s1 + (11/6)*s2
	movapd	%xmm2, %xmm10
	mulsd	.L_c_2_6(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.L_c_m7_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	mulsd	.L_c_11_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm7, %xmm11
	mulsd	.L_c_0_1(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm0		# up accumulator

	# Second up polynomial:
	# -(1/6)*s1 + (5/6)*s2 + (2/6)*s3
	movapd	%xmm3, %xmm10
	mulsd	.L_c_m1_6(%rip), %xmm10
	movapd	%xmm4, %xmm11
	mulsd	.L_c_5_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm5, %xmm11
	mulsd	.L_c_2_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm8, %xmm11
	mulsd	.L_c_0_6(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm10, %xmm0

	# Third up polynomial:
	# (2/6)*s2 + (5/6)*s3 - (1/6)*s4
	movapd	%xmm4, %xmm10
	mulsd	.L_c_2_6(%rip), %xmm10
	movapd	%xmm5, %xmm11
	mulsd	.L_c_5_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm6, %xmm11
	mulsd	.L_c_m1_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm9, %xmm11
	mulsd	.L_c_0_3(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm10, %xmm0

	# up = f*up + (1-f)*s2
	mulsd	%xmm13, %xmm0
	movsd	.L_c_one(%rip), %xmm10
	subsd	%xmm13, %xmm10
	mulsd	%xmm4, %xmm10
	addsd	%xmm10, %xmm0

	# inv = 1 / (0.3*b1 + 0.6*b2 + 0.1*b3)
	movapd	%xmm7, %xmm10
	mulsd	.L_c_0_3(%rip), %xmm10
	movapd	%xmm8, %xmm11
	mulsd	.L_c_0_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm9, %xmm11
	mulsd	.L_c_0_1(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movsd	.L_c_one(%rip), %xmm12
	divsd	%xmm10, %xmm12

	# First um polynomial:
	# -(1/6)*s0 + (5/6)*s1 + (2/6)*s2
	movapd	%xmm2, %xmm10
	mulsd	.L_c_m1_6(%rip), %xmm10
	movapd	%xmm3, %xmm11
	mulsd	.L_c_5_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm4, %xmm11
	mulsd	.L_c_2_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm7, %xmm11
	mulsd	.L_c_0_3(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	movapd	%xmm10, %xmm1		# um accumulator

	# Second um polynomial:
	# (2/6)*s1 + (5/6)*s2 - (1/6)*s3
	movapd	%xmm3, %xmm10
	mulsd	.L_c_2_6(%rip), %xmm10
	movapd	%xmm4, %xmm11
	mulsd	.L_c_5_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm5, %xmm11
	mulsd	.L_c_m1_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm8, %xmm11
	mulsd	.L_c_0_6(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm10, %xmm1

	# Third um polynomial:
	# (11/6)*s2 - (7/6)*s3 + (2/6)*s4
	movapd	%xmm4, %xmm10
	mulsd	.L_c_11_6(%rip), %xmm10
	movapd	%xmm5, %xmm11
	mulsd	.L_c_m7_6(%rip), %xmm11
	addsd	%xmm11, %xmm10
	movapd	%xmm6, %xmm11
	mulsd	.L_c_2_6(%rip), %xmm11
	addsd	%xmm11, %xmm10

	movapd	%xmm9, %xmm11
	mulsd	.L_c_0_1(%rip), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm11, %xmm10
	addsd	%xmm10, %xmm1

	# um = f*um + (1-f)*s2
	mulsd	%xmm13, %xmm1
	movsd	.L_c_one(%rip), %xmm10
	subsd	%xmm13, %xmm10
	mulsd	%xmm4, %xmm10
	addsd	%xmm10, %xmm1

	# Apply the monotonicity limiter.  NaNs follow the C comparison
	# semantics and therefore Skip the limiter.
	movapd	%xmm0, %xmm10
	subsd	%xmm4, %xmm10		# up - s2
	movapd	%xmm4, %xmm11
	subsd	%xmm1, %xmm11		# s2 - um
	mulsd	%xmm11, %xmm10
	xorpd	%xmm11, %xmm11
	ucomisd	%xmm11, %xmm10
	jp	.L_limiter_done
	ja	.L_limiter_done
	movapd	%xmm4, %xmm0
	movapd	%xmm4, %xmm1

.L_limiter_done:
	movsd	%xmm0, (%r8)
	movsd	%xmm1, (%rcx)

	addq	$8, %rsi
	addq	$8, %r8
	addq	$8, %rcx
	decl	%r9d
	jne	.L_variable

	# Output pointers now address the next cell.  Apply the four floors
	# to the cell just completed.
	movsd	-56(%r8), %xmm10
	ucomisd	%xmm10, %xmm14
	jbe	.L_qp_density_done
	movsd	%xmm14, -56(%r8)
.L_qp_density_done:

	movsd	-24(%r8), %xmm10
	ucomisd	%xmm10, %xmm15
	jbe	.L_qp_pressure_done
	movsd	%xmm15, -24(%r8)
.L_qp_pressure_done:

	movsd	-56(%rcx), %xmm10
	ucomisd	%xmm10, %xmm14
	jbe	.L_qm_density_done
	movsd	%xmm14, -56(%rcx)
.L_qm_density_done:

	movsd	-24(%rcx), %xmm10
	ucomisd	%xmm10, %xmm15
	jbe	.L_qm_pressure_done
	movsd	%xmm15, -24(%rcx)
.L_qm_pressure_done:

	addq	$8, %rdx
	decq	%rdi
	jne	.L_cell

	ret
	.size	spark_weno, .-spark_weno

	.section .note.GNU-stack,"",@progbits
