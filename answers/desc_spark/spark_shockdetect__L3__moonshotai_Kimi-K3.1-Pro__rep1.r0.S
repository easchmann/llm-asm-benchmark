	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lneg_point_one:
	.double	-0.1

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
	.p2align 4
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	# rsi points to cell i-1 throughout the loop.

.Lloop:
	# Load pressures of cells i-1, i, and i+1.
	movsd	32(%rsi), %xmm1
	movsd	88(%rsi), %xmm2
	movsd	144(%rsi), %xmm3

	# xmm4 = 0.5 * abs(p(i+1) - p(i-1)).
	movsd	%xmm3, %xmm4
	subsd	%xmm1, %xmm4
	andpd	.Labs_mask(%rip), %xmm4
	mulsd	.Lhalf(%rip), %xmm4

	# xmm5 = 0.5 * min(p(i-1), p(i), p(i+1)).
	movsd	%xmm1, %xmm5
	minsd	%xmm2, %xmm5
	minsd	%xmm3, %xmm5
	mulsd	.Lhalf(%rip), %xmm5

	# Reject if the pressure condition does not hold.
	ucomisd	%xmm5, %xmm4
	jb	.Lzero

	# Sound speed of cell i-1: sqrt(gamma*p/max(density,tiny)).
	movsd	0(%rsi), %xmm6
	maxsd	%xmm0, %xmm6
	mulsd	40(%rsi), %xmm1
	divsd	%xmm6, %xmm1
	sqrtsd	%xmm1, %xmm1

	# Sound speed of cell i.
	movsd	56(%rsi), %xmm6
	maxsd	%xmm0, %xmm6
	mulsd	96(%rsi), %xmm2
	divsd	%xmm6, %xmm2
	sqrtsd	%xmm2, %xmm2

	# Sound speed of cell i+1.
	movsd	112(%rsi), %xmm6
	maxsd	%xmm0, %xmm6
	mulsd	152(%rsi), %xmm3
	divsd	%xmm6, %xmm3
	sqrtsd	%xmm3, %xmm3

	# xmm1 = smallest of the three sound speeds.
	minsd	%xmm2, %xmm1
	minsd	%xmm3, %xmm1

	# xmm5 = -0.1 * minimum sound speed.
	movsd	.Lneg_point_one(%rip), %xmm5
	mulsd	%xmm1, %xmm5

	# xmm6 = 0.5 * (u(i+1) - u(i-1)).
	movsd	120(%rsi), %xmm6
	subsd	8(%rsi), %xmm6
	mulsd	.Lhalf(%rip), %xmm6

	# Compare in reverse order so unordered comparisons also fail.
	# Reject when (-0.1*cmin) < velocity_difference.
	ucomisd	%xmm6, %xmm5
	jb	.Lzero

	movq	$1, (%rdx)
	jmp	.Lnext

.Lzero:
	movq	$0, (%rdx)

.Lnext:
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
	ret

	.size	spark_shockdetect, .-spark_shockdetect
	.section .note.GNU-stack,"",@progbits
