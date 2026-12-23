	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	# rdi = n, rsi = q, rdx = flat
	# r8 points to cell j = i-1; initially this is cell -1.
	leaq	112(%rsi), %r8
	xorl	%ecx, %ecx

.Louter:
	movsd	.LC_one(%rip), %xmm0	# running minimum
	movq	%r8, %r9
	movl	$3, %r10d		# j = i-1, i, i+1

.Linner:
	# A value is different from 1 only when u[j+1] < u[j-1].
	movsd	64(%r9), %xmm1
	ucomisd	-48(%r9), %xmm1
	jp	.Lnext_j			# unordered: comparison is false
	jae	.Lnext_j

	# xmm1 = d = abs(p[j+1] - p[j-1]).
	movsd	88(%r9), %xmm1
	subsd	-24(%r9), %xmm1
	andpd	.LC_abs_mask(%rip), %xmm1

	# xmm2 = max(abs(p[j+2] - p[j-2]), 1e-99).
	movsd	144(%r9), %xmm2
	subsd	-80(%r9), %xmm2
	andpd	.LC_abs_mask(%rip), %xmm2
	maxsd	.LC_tiny(%rip), %xmm2

	# xmm1 = beta, xmm3 = z = d / (gamma[j] * p[j]).
	movapd	%xmm1, %xmm3
	divsd	%xmm2, %xmm1
	movsd	40(%r9), %xmm2
	mulsd	32(%r9), %xmm2
	divsd	%xmm2, %xmm3

	# xmm4 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1).
	movsd	.LC_085(%rip), %xmm4
	subsd	%xmm1, %xmm4
	divsd	.LC_01(%rip), %xmm4
	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm4
	minsd	.LC_one(%rip), %xmm4

	# xmm5 = min((0.75 - z) / (0.75 - 0.25), 1).
	movsd	.LC_075(%rip), %xmm5
	subsd	%xmm3, %xmm5
	divsd	.LC_05(%rip), %xmm5
	minsd	.LC_one(%rip), %xmm5

	# Take the larger candidate, then update the three-cell minimum.
	maxsd	%xmm5, %xmm4
	minsd	%xmm4, %xmm0

.Lnext_j:
	addq	$56, %r9
	decl	%r10d
	jne	.Linner

	movsd	%xmm0, (%rdx,%rcx,8)
	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jne	.Louter
	ret
	.size	spark_flattening, .-spark_flattening

	.section	.rodata
	.p2align	4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_tiny:
	.double	1.0e-99
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_01:
	.double	0.1
.LC_05:
	.double	0.5
.LC_one:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
