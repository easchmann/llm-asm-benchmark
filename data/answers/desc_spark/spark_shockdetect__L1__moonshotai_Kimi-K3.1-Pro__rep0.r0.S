	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	movq	%rdi, %rcx		# loop count
	movq	%rsi, %r8		# r8 points at cell i-1 (initially cell -1)

	# c[-1] = sqrt(gamma * p / max(rho, tiny)), kept in xmm3.
	movsd	0(%r8), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	40(%r8), %xmm3
	mulsd	32(%r8), %xmm3
	divsd	%xmm1, %xmm3
	sqrtsd	%xmm3, %xmm3

	# c[0], kept in xmm4.
	movsd	56(%r8), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	96(%r8), %xmm4
	mulsd	88(%r8), %xmm4
	divsd	%xmm1, %xmm4
	sqrtsd	%xmm4, %xmm4

.Lloop:
	# Compute c[i+1] in xmm5.  Relative to cell i-1 at r8,
	# cell i+1 starts at offset 112.
	movsd	112(%r8), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	152(%r8), %xmm5
	mulsd	144(%r8), %xmm5
	divsd	%xmm1, %xmm5
	sqrtsd	%xmm5, %xmm5

	# pmin = min(p[i-1], p[i], p[i+1]).
	movsd	32(%r8), %xmm6
	minsd	88(%r8), %xmm6
	minsd	144(%r8), %xmm6

	# cmin = min(c[i-1], c[i], c[i+1]).
	movsd	%xmm3, %xmm7
	minsd	%xmm4, %xmm7
	minsd	%xmm5, %xmm7

	# div = 0.5 * (u[i+1] - u[i-1]).
	movsd	120(%r8), %xmm8
	subsd	8(%r8), %xmm8
	mulsd	.Lhalf(%rip), %xmm8

	# grad = abs(0.5 * (p[i+1] - p[i-1])).
	movsd	144(%r8), %xmm9
	subsd	32(%r8), %xmm9
	mulsd	.Lhalf(%rip), %xmm9
	andpd	.Labs_mask(%rip), %xmm9

	# First condition: grad >= 0.5 * pmin.
	mulsd	.Lhalf(%rip), %xmm6
	xorl	%eax, %eax
	ucomisd	%xmm6, %xmm9
	setae	%al			# unordered also produces false

	# Second condition: -(0.1 * cmin) >= div.
	mulsd	.Ltenth(%rip), %xmm7
	xorpd	.Lsign_mask(%rip), %xmm7
	xorl	%r10d, %r10d
	ucomisd	%xmm8, %xmm7
	setae	%r10b

	andl	%r10d, %eax
	movq	%rax, (%rdx)
	addq	$8, %rdx

	# Roll the sound-speed window forward by one cell.
	movsd	%xmm4, %xmm3
	movsd	%xmm5, %xmm4
	addq	$56, %r8

	decq	%rcx
	jnz	.Lloop

	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0
.Lsign_mask:
	.quad	0x8000000000000000
	.quad	0
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1

	.section	.note.GNU-stack,"",@progbits
