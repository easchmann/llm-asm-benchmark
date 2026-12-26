	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lhalf:
	.double	0.5
.Lneg_tenth:
	.double	-0.1

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	# During each iteration, rsi points to cell i-1 (seven doubles).

.Lloop:
	# Load the three pressures and find their minimum.
	movsd	32(%rsi), %xmm1		# pressure of cell i-1
	movsd	88(%rsi), %xmm2		# pressure of cell i
	movsd	144(%rsi), %xmm3	# pressure of cell i+1

	movsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4		# xmm4 = minimum pressure

	# Form 0.5 * abs(p(i+1) - p(i-1)).
	subsd	%xmm1, %xmm3
	andpd	.Labs_mask(%rip), %xmm3
	mulsd	.Lhalf(%rip), %xmm3

	# Form 0.5 * minimum pressure and test the pressure condition.
	mulsd	.Lhalf(%rip), %xmm4
	ucomisd	%xmm4, %xmm3
	jb	.Lnot_shock

	# Find min(gamma * pressure / max(density, tiny)) over the
	# three cells.  Taking its square root gives the minimum sound speed.

	# Cell i-1.
	movsd	0(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	movsd	40(%rsi), %xmm6
	mulsd	32(%rsi), %xmm6
	divsd	%xmm5, %xmm6

	# Cell i.
	movsd	56(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	movsd	96(%rsi), %xmm7
	mulsd	88(%rsi), %xmm7
	divsd	%xmm5, %xmm7
	minsd	%xmm7, %xmm6

	# Cell i+1.
	movsd	112(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	movsd	152(%rsi), %xmm7
	mulsd	144(%rsi), %xmm7
	divsd	%xmm5, %xmm7
	minsd	%xmm7, %xmm6

	sqrtsd	%xmm6, %xmm6		# minimum sound speed
	mulsd	.Lneg_tenth(%rip), %xmm6	# -0.1 * minimum sound speed

	# Test 0.5 * (u(i+1) - u(i-1)) <= -0.1 * minimum sound speed.
	movsd	120(%rsi), %xmm5
	subsd	8(%rsi), %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	ucomisd	%xmm5, %xmm6
	jb	.Lnot_shock

	movq	$1, (%rdx)
	jmp	.Lnext

.Lnot_shock:
	movq	$0, (%rdx)

.Lnext:
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .note.GNU-stack,"",@progbits
