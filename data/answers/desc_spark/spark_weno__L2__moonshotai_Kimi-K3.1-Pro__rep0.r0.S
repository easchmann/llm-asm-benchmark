	.text
	.p2align 4
	.globl spark_weno
	.type spark_weno, @function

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
	# During the cell loop, rsi addresses q_{i-2}, variable zero.
	# Stack slots:
	#    0: smalldens       8: smallpres
	#   16: flat[i]        24: 1-flat[i]
	#   32: q_i            40: P1
	#   48: P2             56: P3
	#   64: M1             72: M2
	#   80: M3             88: beta1
	#   96: beta2         104: beta3
	#  112: tau5          120: u+
	#  128: u-

	subq	$144, %rsp
	movsd	%xmm0, 0(%rsp)
	movsd	%xmm1, 8(%rsp)

.L_cell_loop:
	movsd	(%rdx), %xmm0
	movsd	%xmm0, 16(%rsp)
	movsd	.L_one(%rip), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%rsp)

	xorl	%r9d, %r9d

.L_variable_loop:
	# xmm0 ... xmm4 = q_{i-2} ... q_{i+2}
	movsd	0(%rsi,%r9), %xmm0
	movsd	56(%rsi,%r9), %xmm1
	movsd	112(%rsi,%r9), %xmm2
	movsd	168(%rsi,%r9), %xmm3
	movsd	224(%rsi,%r9), %xmm4
	movsd	%xmm2, 32(%rsp)

	# P1 = (1/3)a - (7/6)b + (11/6)c
	movsd	%xmm0, %xmm5
	mulsd	.L_c_1_3(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.L_c_7_6(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_c_11_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 40(%rsp)

	# P2 = -(1/6)b + (5/6)c + (1/3)d
	movsd	%xmm1, %xmm5
	mulsd	.L_c_1_6(%rip), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_c_5_6(%rip), %xmm6
	subsd	%xmm5, %xmm6
	movsd	%xmm3, %xmm5
	mulsd	.L_c_1_3(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 48(%rsp)

	# P3 = (1/3)c + (5/6)d - (1/6)e
	movsd	%xmm2, %xmm5
	mulsd	.L_c_1_3(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_c_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	mulsd	.L_c_1_6(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 56(%rsp)

	# M1 = -(1/6)a + (5/6)b + (1/3)c
	movsd	%xmm0, %xmm5
	mulsd	.L_c_1_6(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.L_c_5_6(%rip), %xmm6
	subsd	%xmm5, %xmm6
	movsd	%xmm2, %xmm5
	mulsd	.L_c_1_3(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 64(%rsp)

	# M2 = (1/3)b + (5/6)c - (1/6)d
	movsd	%xmm1, %xmm5
	mulsd	.L_c_1_3(%rip), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.L_c_5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_c_1_6(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm5, 72(%rsp)

	# M3 = (11/6)c - (7/6)d + (1/3)e
	movsd	%xmm2, %xmm5
	mulsd	.L_c_11_6(%rip), %xmm5
	movsd	%xmm3, %xmm6
	mulsd	.L_c_7_6(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movsd	%xmm4, %xmm6
	mulsd	.L_c_1_3(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 80(%rsp)

	# beta1:
	#   xmm5 = a - 2*b + c
	#   xmm6 = a - 4*b + 3*c
	movsd	%xmm0, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm2, %xmm5

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.L_c_4(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.L_c_3(%rip), %xmm7
	addsd	%xmm7, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.L_c_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 88(%rsp)

	# beta2:
	#   xmm5 = b - 2*c + d
	#   xmm6 = b - d
	movsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm5

	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.L_c_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 96(%rsp)

	# beta3:
	#   xmm5 = c - 2*d + e
	#   xmm6 = 3*c - 4*d + e
	movsd	%xmm2, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm6
	subsd	%xmm6, %xmm5
	addsd	%xmm4, %xmm5

	movsd	%xmm2, %xmm6
	mulsd	.L_c_3(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.L_c_4(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6

	mulsd	%xmm5, %xmm5
	mulsd	.L_c_13_12(%rip), %xmm5
	mulsd	%xmm6, %xmm6
	mulsd	.L_c_1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 104(%rsp)

	# tau5 = abs(beta1-beta3)
	movsd	88(%rsp), %xmm5
	subsd	104(%rsp), %xmm5
	andpd	.L_abs_mask(%rip), %xmm5
	movsd	%xmm5, 112(%rsp)

	# Right-face alpha values, linear weights (0.1, 0.6, 0.3).
	movsd	88(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm8
	divsd	%xmm1, %xmm8
	addsd	.L_one(%rip), %xmm8
	mulsd	.L_gp_1(%rip), %xmm8

	movsd	96(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm9
	divsd	%xmm1, %xmm9
	addsd	.L_one(%rip), %xmm9
	mulsd	.L_gp_2(%rip), %xmm9

	movsd	104(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm10
	divsd	%xmm1, %xmm10
	addsd	.L_one(%rip), %xmm10
	mulsd	.L_gp_3(%rip), %xmm10

	# Normalize to obtain omega+.
	movsd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm8
	divsd	%xmm11, %xmm9
	divsd	%xmm11, %xmm10

	# Weighted right-face candidate.
	mulsd	40(%rsp), %xmm8
	mulsd	48(%rsp), %xmm9
	mulsd	56(%rsp), %xmm10
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8

	# u+ = f*WENO + (1-f)*q_i
	mulsd	16(%rsp), %xmm8
	movsd	32(%rsp), %xmm12
	mulsd	24(%rsp), %xmm12
	addsd	%xmm12, %xmm8
	movsd	%xmm8, 120(%rsp)

	# Left-face alpha values, linear weights (0.3, 0.6, 0.1).
	movsd	88(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm8
	divsd	%xmm1, %xmm8
	addsd	.L_one(%rip), %xmm8
	mulsd	.L_gm_1(%rip), %xmm8

	movsd	96(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm9
	divsd	%xmm1, %xmm9
	addsd	.L_one(%rip), %xmm9
	mulsd	.L_gm_2(%rip), %xmm9

	movsd	104(%rsp), %xmm1
	addsd	.L_eps(%rip), %xmm1
	movsd	112(%rsp), %xmm10
	divsd	%xmm1, %xmm10
	addsd	.L_one(%rip), %xmm10
	mulsd	.L_gm_3(%rip), %xmm10

	# Normalize to obtain omega-.
	movsd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm8
	divsd	%xmm11, %xmm9
	divsd	%xmm11, %xmm10

	# Weighted left-face candidate.
	mulsd	64(%rsp), %xmm8
	mulsd	72(%rsp), %xmm9
	mulsd	80(%rsp), %xmm10
	addsd	%xmm9, %xmm8
	addsd	%xmm10, %xmm8

	# u- = f*WENO + (1-f)*q_i
	mulsd	16(%rsp), %xmm8
	movsd	32(%rsp), %xmm12
	mulsd	24(%rsp), %xmm12
	addsd	%xmm12, %xmm8
	movsd	%xmm8, 128(%rsp)

	# Apply the monotonicity limiter:
	# ((u+ - q_i)*(q_i - u-) <= 0) -> u+ = u- = q_i.
	movsd	120(%rsp), %xmm8
	subsd	32(%rsp), %xmm8
	movsd	32(%rsp), %xmm9
	subsd	128(%rsp), %xmm9
	mulsd	%xmm9, %xmm8

	xorpd	%xmm10, %xmm10
	ucomisd	%xmm10, %xmm8
	jp	.L_keep_values		# An unordered comparison is false in C.
	jbe	.L_limit_values

.L_keep_values:
	movsd	120(%rsp), %xmm8
	movsd	128(%rsp), %xmm9
	jmp	.L_apply_floors

.L_limit_values:
	movsd	32(%rsp), %xmm8
	movsd	%xmm8, %xmm9

.L_apply_floors:
	# Density is variable 0 and pressure is variable 4.
	testq	%r9, %r9
	jz	.L_density_floor
	cmpq	$32, %r9
	je	.L_pressure_floor
	jmp	.L_store_values

.L_density_floor:
	maxsd	0(%rsp), %xmm8
	maxsd	0(%rsp), %xmm9
	jmp	.L_store_values

.L_pressure_floor:
	maxsd	8(%rsp), %xmm8
	maxsd	8(%rsp), %xmm9

.L_store_values:
	movsd	%xmm8, (%r8,%r9)	# qp[7*i+v]
	movsd	%xmm9, (%rcx,%r9)	# qm[7*i+v]

	addq	$8, %r9
	cmpq	$56, %r9
	jb	.L_variable_loop

	addq	$56, %rsi
	addq	$8, %rdx
	addq	$56, %rcx
	addq	$56, %r8
	decq	%rdi
	jnz	.L_cell_loop

	addq	$144, %rsp
	ret

	.size spark_weno, .-spark_weno

	.section .rodata
	.p2align 3
.L_one:
	.double 1.0
.L_c_1_6:
	.double 0.166666666666666666666666666666666667
.L_c_1_3:
	.double 0.333333333333333333333333333333333333
.L_c_5_6:
	.double 0.833333333333333333333333333333333333
.L_c_7_6:
	.double 1.166666666666666666666666666666666667
.L_c_11_6:
	.double 1.833333333333333333333333333333333333
.L_c_13_12:
	.double 1.083333333333333333333333333333333333
.L_c_1_4:
	.double 0.25
.L_c_3:
	.double 3.0
.L_c_4:
	.double 4.0
.L_eps:
	.double 1.0e-36
.L_gp_1:
	.double 0.1
.L_gp_2:
	.double 0.6
.L_gp_3:
	.double 0.3
.L_gm_1:
	.double 0.3
.L_gm_2:
	.double 0.6
.L_gm_3:
	.double 0.1

	.p2align 4
.L_abs_mask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.section .note.GNU-stack,"",@progbits
