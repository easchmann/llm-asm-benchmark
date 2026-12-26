	.section	.rodata
	.p2align	3
.Leta:
	.double	1e-99
.Lc085:
	.double	0.85
.Lc075:
	.double	0.75
.Lhalf:
	.double	0.5
.Lone:
	.double	1.0

	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
	.p2align	4
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	# r8 points to the beginning of cell i.  Cell -2 begins at q.
	leaq	112(%rsi), %r8

	# Division denominator for a_i: 0.85 - 0.75.
	movsd	.Lc085(%rip), %xmm7
	subsd	.Lc075(%rip), %xmm7

	xorl	%eax, %eax

.Lloop:
	# Delta p_i = abs(p_{i+1} - p_{i-1}).
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	movapd	%xmm0, %xmm6		# Preserve Delta p_i for Z_i.

	# b_i = Delta p_i / max(eta, abs(p_{i+2} - p_{i-2})).
	movsd	144(%r8), %xmm1
	subsd	-80(%r8), %xmm1
	andpd	.Labs_mask(%rip), %xmm1
	maxsd	.Leta(%rip), %xmm1
	divsd	%xmm1, %xmm0

	# a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75))).
	movsd	.Lc085(%rip), %xmm2
	subsd	%xmm0, %xmm2
	divsd	%xmm7, %xmm2
	minsd	.Lone(%rip), %xmm2
	xorpd	%xmm3, %xmm3
	maxsd	%xmm3, %xmm2

	# If u_{i+1} >= u_i, the result is one.  Treat an unordered
	# comparison as not satisfying u_{i+1} < u_i.
	movsd	64(%r8), %xmm0
	comisd	8(%r8), %xmm0
	jp	.Loutput_one
	jae	.Loutput_one

	# Z_i = Delta p_i / (gamma_i * p_i).
	movsd	32(%r8), %xmm3
	mulsd	40(%r8), %xmm3
	movapd	%xmm6, %xmm4
	divsd	%xmm3, %xmm4

	# f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25))).
	movsd	.Lc075(%rip), %xmm5
	subsd	%xmm4, %xmm5
	divsd	.Lhalf(%rip), %xmm5
	minsd	.Lone(%rip), %xmm5
	maxsd	%xmm5, %xmm2
	jmp	.Lstore

.Loutput_one:
	movsd	.Lone(%rip), %xmm2

.Lstore:
	movsd	%xmm2, (%rdx,%rax,8)
	incq	%rax
	addq	$56, %r8
	cmpq	%rdi, %rax
	jb	.Lloop

	ret
	.size	ni_flattening, .-ni_flattening

	.section	.note.GNU-stack,"",@progbits
