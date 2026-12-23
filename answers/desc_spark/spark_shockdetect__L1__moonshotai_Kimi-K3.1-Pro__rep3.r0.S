	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
	.p2align	4
spark_shockdetect:
	# Arguments:
	#   rdi  = n
	#   rsi  = q
	#   xmm0 = tiny
	#   rdx  = shock
	#
	# xmm1 and xmm2 hold c[i-1] and c[i].  Initially these are
	# c[-1] and c[0].  r8 points to the base of cell i-1.

	# c[-1] = sqrt(gamma[-1] * p[-1] / max(rho[-1], tiny))
	movsd	0(%rsi), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	32(%rsi), %xmm4
	mulsd	40(%rsi), %xmm4
	divsd	%xmm1, %xmm4
	sqrtsd	%xmm4, %xmm1

	# c[0]
	movsd	56(%rsi), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	88(%rsi), %xmm4
	mulsd	96(%rsi), %xmm4
	divsd	%xmm2, %xmm4
	sqrtsd	%xmm4, %xmm2

	movq	%rsi, %r8

.Lloop:
	# Compute c[i+1].  The base of cell i+1 is 112 bytes beyond
	# the base of cell i-1.
	movsd	112(%r8), %xmm3
	maxsd	%xmm0, %xmm3
	movsd	144(%r8), %xmm4
	mulsd	152(%r8), %xmm4
	divsd	%xmm3, %xmm4
	sqrtsd	%xmm4, %xmm3

	# xmm4 = 0.5 * min(p[i-1], p[i], p[i+1])
	movsd	32(%r8), %xmm4
	minsd	88(%r8), %xmm4
	minsd	144(%r8), %xmm4
	mulsd	.Lhalf(%rip), %xmm4

	# xmm5 = cmin, subsequently changed to -(0.1 * cmin)
	movapd	%xmm1, %xmm5
	minsd	%xmm2, %xmm5
	minsd	%xmm3, %xmm5
	mulsd	.Ltenth(%rip), %xmm5
	xorpd	.Lsign_mask(%rip), %xmm5

	# xmm6 = div = 0.5 * (u[i+1] - u[i-1])
	movsd	120(%r8), %xmm6
	subsd	8(%r8), %xmm6
	mulsd	.Lhalf(%rip), %xmm6

	# xmm7 = grad = abs(0.5 * (p[i+1] - p[i-1]))
	movsd	144(%r8), %xmm7
	subsd	32(%r8), %xmm7
	mulsd	.Lhalf(%rip), %xmm7
	andpd	.Labs_mask(%rip), %xmm7

	# Reject if grad < 0.5*pmin, or if -(0.1*cmin) < div.
	# Unordered comparisons also reject, as the C comparisons would.
	ucomisd	%xmm4, %xmm7
	jb	.Lno_shock
	ucomisd	%xmm6, %xmm5
	jb	.Lno_shock

	movq	$1, (%rdx)
	jmp	.Lnext

.Lno_shock:
	movq	$0, (%rdx)

.Lnext:
	# Advance one cell and roll the sound-speed window forward.
	addq	$56, %r8
	addq	$8, %rdx
	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm2
	decq	%rdi
	jnz	.Lloop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lsign_mask:
	.quad	0x8000000000000000
	.quad	0
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1

	.section	.note.GNU-stack,"",@progbits
