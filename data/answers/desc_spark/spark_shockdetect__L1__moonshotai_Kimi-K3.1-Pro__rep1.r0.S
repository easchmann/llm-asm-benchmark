	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	# Arguments:
	#   rdi   = n (used as the loop counter)
	#   rsi   = q, initially pointing to cell -1
	#   xmm0  = tiny
	#   rdx   = shock
	#
	# Keep the three sound speeds needed by the current cell in xmm1-xmm3:
	#   xmm1 = c[i-1], xmm2 = c[i], xmm3 = c[i+1].
	# Thus only n+2 sound-speed evaluations are needed and no temporary
	# array is required.

	movsd	%xmm0, %xmm15			# xmm15 = tiny

	# c[-1] = sqrt(gamma[-1] * p[-1] / max(rho[-1], tiny))
	movsd	0(%rsi), %xmm1
	maxsd	%xmm15, %xmm1
	movsd	32(%rsi), %xmm8
	mulsd	40(%rsi), %xmm8
	divsd	%xmm1, %xmm8
	sqrtsd	%xmm8, %xmm1

	# c[0]; cell 0 begins 56 bytes after cell -1.
	movsd	56(%rsi), %xmm2
	maxsd	%xmm15, %xmm2
	movsd	88(%rsi), %xmm8
	mulsd	96(%rsi), %xmm8
	divsd	%xmm2, %xmm8
	sqrtsd	%xmm8, %xmm2

.Lloop:
	# At loop entry rsi points to cell i-1.  Cells i and i+1 are
	# therefore at displacements 56 and 112, respectively.

	# c[i+1]
	movsd	112(%rsi), %xmm3
	maxsd	%xmm15, %xmm3
	movsd	144(%rsi), %xmm8
	mulsd	152(%rsi), %xmm8
	divsd	%xmm3, %xmm8
	sqrtsd	%xmm8, %xmm3

	# xmm4 = min(p[i-1], p[i], p[i+1])
	movsd	32(%rsi), %xmm4
	minsd	88(%rsi), %xmm4
	minsd	144(%rsi), %xmm4

	# xmm5 = min(c[i-1], c[i], c[i+1])
	movapd	%xmm1, %xmm5
	minsd	%xmm2, %xmm5
	minsd	%xmm3, %xmm5

	# xmm6 = div = 0.5 * (u[i+1] - u[i-1])
	movsd	120(%rsi), %xmm6
	subsd	8(%rsi), %xmm6
	mulsd	.Lhalf(%rip), %xmm6

	# xmm7 = grad = abs(0.5 * (p[i+1] - p[i-1]))
	movsd	144(%rsi), %xmm7
	subsd	32(%rsi), %xmm7
	mulsd	.Lhalf(%rip), %xmm7
	andpd	.Labs_mask(%rip), %xmm7

	# Turn the two minima into the thresholds used by the comparisons.
	mulsd	.Lhalf(%rip), %xmm4		# 0.5 * pmin
	mulsd	.Lneg_tenth(%rip), %xmm5	# -(0.1 * cmin)

	# setae implements an ordered >= comparison.  Combine both predicates
	# and store a full 64-bit long containing either zero or one.
	xorl	%eax, %eax
	xorl	%ecx, %ecx
	comisd	%xmm4, %xmm7			# grad >= 0.5 * pmin
	setae	%al
	comisd	%xmm6, %xmm5			# -(0.1*cmin) >= div
	setae	%cl
	andl	%ecx, %eax
	movq	%rax, (%rdx)

	# Shift the sound-speed window and advance to the next cell.
	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm2
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5
.Lneg_tenth:
	.double	-0.1

	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0xffffffffffffffff

	.section	.note.GNU-stack,"",@progbits
