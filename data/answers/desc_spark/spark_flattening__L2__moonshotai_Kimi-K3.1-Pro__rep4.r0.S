	.section .rodata
	.p2align 4
.L_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.L_eta:
	.double	1.0e-99
.L_zero:
	.double	0.0
.L_one:
	.double	1.0
.L_c085:
	.double	0.85
.L_c075:
	.double	0.75

	.text

# Compute f_j in xmm13.
# On entry, rcx points to p_j, and xmm12 contains 0.85 - 0.75.
# Clobbers xmm0-xmm5 and flags; preserves rcx and xmm12-xmm15.
	.macro	CALC_F
	movsd	.L_one(%rip), %xmm13

	# u_{j+1} < u_{j-1} is the condition for doing the calculation.
	movsd	32(%rcx), %xmm0
	ucomisd	-80(%rcx), %xmm0
	jp	.L_f_done\@
	jae	.L_f_done\@

	# xmm0 = |p_{j+1} - p_{j-1}|
	movsd	56(%rcx), %xmm0
	subsd	-56(%rcx), %xmm0
	andpd	.L_abs_mask(%rip), %xmm0

	# xmm1 = max(eta, |p_{j+2} - p_{j-2}|)
	movsd	112(%rcx), %xmm1
	subsd	-112(%rcx), %xmm1
	andpd	.L_abs_mask(%rip), %xmm1
	maxsd	.L_eta(%rip), %xmm1

	# b_j and a_j
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	.L_c085(%rip), %xmm3
	subsd	%xmm2, %xmm3
	divsd	%xmm12, %xmm3
	minsd	.L_one(%rip), %xmm3
	maxsd	.L_zero(%rip), %xmm3

	# Z_j = Delta p_j / (gamma_j * p_j)
	movsd	(%rcx), %xmm4
	mulsd	8(%rcx), %xmm4
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5

	# max(a_j, min(1, (0.75 - Z_j) / 0.5))
	movsd	.L_c075(%rip), %xmm4
	subsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm4
	minsd	.L_one(%rip), %xmm4
	maxsd	%xmm4, %xmm3
	movapd	%xmm3, %xmm13

.L_f_done\@:
	.endm

	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	# Evaluate the width constant with binary64 arithmetic.
	movsd	.L_c085(%rip), %xmm12
	subsd	.L_c075(%rip), %xmm12

	# Pressure of cell -1 is q[7*(-1+3)+4], at byte offset 144.
	leaq	144(%rsi), %rcx

	CALC_F				# f_{-1}
	addq	$56, %rcx
	movapd	%xmm13, %xmm14

	CALC_F				# f_0
	addq	$56, %rcx		# rcx now points to p_1
	movapd	%xmm13, %xmm15

.L_output_loop:
	CALC_F				# f_{i+1}

	# flat[i] = min(f_{i-1}, f_i, f_{i+1})
	movapd	%xmm14, %xmm0
	minsd	%xmm15, %xmm0
	minsd	%xmm13, %xmm0
	movsd	%xmm0, (%rdx)

	# Advance the three-value sliding window.
	movapd	%xmm15, %xmm14
	movapd	%xmm13, %xmm15
	addq	$56, %rcx
	addq	$8, %rdx
	decq	%rdi
	jne	.L_output_loop

	ret
	.size	spark_flattening, .-spark_flattening

	.section .note.GNU-stack,"",@progbits
