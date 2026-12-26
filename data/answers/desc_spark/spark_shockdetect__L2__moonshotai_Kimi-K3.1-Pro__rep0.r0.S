	.text
	.p2align	4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
	# r8 points to cell i-1; cells occupy 56 bytes.
	movq	%rsi, %r8
	movq	%rdi, %rcx

	movsd	.Lhalf(%rip), %xmm11
	movsd	.Lneg_tenth(%rip), %xmm12
	movapd	.Labs_mask(%rip), %xmm13

	# c_{-1} = sqrt(gamma * p / max(rho, tiny))
	movsd	0(%r8), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	32(%r8), %xmm5
	mulsd	40(%r8), %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm1

	# c_0
	movsd	56(%r8), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	88(%r8), %xmm5
	mulsd	96(%r8), %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm2

	.p2align	4
.Lloop:
	# xmm1 = c_{i-1}, xmm2 = c_i.  Compute c_{i+1}.
	movsd	112(%r8), %xmm4
	maxsd	%xmm0, %xmm4
	movsd	144(%r8), %xmm5
	mulsd	152(%r8), %xmm5
	divsd	%xmm4, %xmm5
	sqrtsd	%xmm5, %xmm3

	# Minimum of the three sound speeds.
	movapd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4

	# G = abs(0.5 * (p_{i+1} - p_{i-1}))
	movsd	32(%r8), %xmm5
	movsd	144(%r8), %xmm6
	subsd	%xmm5, %xmm6
	mulsd	%xmm11, %xmm6
	andpd	%xmm13, %xmm6

	# xmm7 = 0.5 * min(p_{i-1}, p_i, p_{i+1})
	movsd	32(%r8), %xmm7
	minsd	88(%r8), %xmm7
	minsd	144(%r8), %xmm7
	mulsd	%xmm11, %xmm7

	# D = 0.5 * (u_{i+1} - u_{i-1})
	movsd	120(%r8), %xmm8
	subsd	8(%r8), %xmm8
	mulsd	%xmm11, %xmm8

	# Second threshold: -0.1 * c_min.
	movapd	%xmm4, %xmm9
	mulsd	%xmm12, %xmm9

	# Form (G >= threshold1) && (D <= threshold2).
	# Reversing the second comparison makes unordered results fail too.
	xorl	%eax, %eax
	ucomisd	%xmm7, %xmm6
	setae	%al

	xorl	%r10d, %r10d
	ucomisd	%xmm8, %xmm9
	setae	%r10b

	andl	%r10d, %eax
	movq	%rax, (%rdx)
	addq	$8, %rdx

	# Advance the rolling pair of sound speeds and cell pointer.
	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm2
	addq	$56, %r8

	decq	%rcx
	jne	.Lloop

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
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
