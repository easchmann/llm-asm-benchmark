	.text
	.p2align 4
	.globl spark_shockdetect
	.type spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	# rsi points to the left cell of the current three-cell window.

.Lloop:
	movsd	.L_dbl_max(%rip), %xmm1		# minp
	movsd	.L_dbl_max(%rip), %xmm2		# minc

	# Left cell (i - 1): pressure and sound speed.
	movsd	32(%rsi), %xmm3			# p
	movsd	0(%rsi), %xmm4			# density
	maxsd	%xmm0, %xmm4			# max(density, tiny)
	movsd	40(%rsi), %xmm5			# gamma
	mulsd	%xmm3, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm4			# sound speed
	minsd	%xmm3, %xmm1
	minsd	%xmm4, %xmm2

	# Center cell (i).
	movsd	88(%rsi), %xmm3
	movsd	56(%rsi), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	96(%rsi), %xmm5
	mulsd	%xmm3, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm4
	minsd	%xmm3, %xmm1
	minsd	%xmm4, %xmm2

	# Right cell (i + 1).
	movsd	144(%rsi), %xmm3
	movsd	112(%rsi), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	152(%rsi), %xmm5
	mulsd	%xmm3, %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm4
	minsd	%xmm3, %xmm1
	minsd	%xmm4, %xmm2

	# divv = 0.5 * (vx[i+1] - vx[i-1]).
	movsd	120(%rsi), %xmm6
	subsd	8(%rsi), %xmm6
	mulsd	.L_half(%rip), %xmm6

	# gradp = abs(0.5 * (p[i+1] - p[i-1])).
	movsd	144(%rsi), %xmm7
	subsd	32(%rsi), %xmm7
	mulsd	.L_half(%rip), %xmm7
	andpd	.L_abs_mask(%rip), %xmm7

	# First test: gradp >= 0.5 * minp.
	movsd	%xmm1, %xmm8
	mulsd	.L_half(%rip), %xmm8
	xorl	%eax, %eax
	ucomisd	%xmm8, %xmm7
	jb	.Lstore				# Also rejects unordered comparisons.

	# Second test: -(0.1 * minc) >= divv.
	movsd	%xmm2, %xmm8
	mulsd	.L_tenth(%rip), %xmm8
	xorpd	.L_sign_mask(%rip), %xmm8
	ucomisd	%xmm6, %xmm8
	setae	%al				# Unordered gives zero.

.Lstore:
	movq	%rax, (%rdx)
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
	ret
	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.p2align 4
.L_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0
.L_sign_mask:
	.quad	0x8000000000000000
	.quad	0
.L_dbl_max:
	.quad	0x7fefffffffffffff
.L_half:
	.double	0.5
.L_tenth:
	.double	0.1

	.section .note.GNU-stack,"",@progbits
