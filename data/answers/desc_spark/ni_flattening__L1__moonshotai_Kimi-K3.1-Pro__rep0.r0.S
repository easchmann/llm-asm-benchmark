	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
	.double	1.0
.Ltiny:
	.double	1.0e-99
.Lc085:
	.double	0.85
.Lc010:
	.double	0.10
.Lc075:
	.double	0.75
.Lc050:
	.double	0.50

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	/* r8 points to the seven doubles of cell i, initially cell 0. */
	leaq	112(%rsi), %r8
	xorl	%ecx, %ecx

.Lloop:
	/* d1 = abs(p[i+1] - p[i-1]) */
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	.Labs_mask(%rip), %xmm0

	/* d2 = abs(p[i+2] - p[i-2]), then max(d2, 1e-99) */
	movsd	144(%r8), %xmm1
	subsd	-80(%r8), %xmm1
	andpd	.Labs_mask(%rip), %xmm1
	maxsd	.Ltiny(%rip), %xmm1

	/* b = d1 / max(d2, 1e-99) */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* gamma[i] * p[i] */
	movsd	32(%r8), %xmm1
	mulsd	40(%r8), %xmm1

	/* a = max(0, min(1, (0.85 - b) / 0.10)) */
	movsd	.Lc085(%rip), %xmm4
	subsd	%xmm2, %xmm4
	divsd	.Lc010(%rip), %xmm4
	minsd	.Lone(%rip), %xmm4
	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm4

	/* z = d1 / (gamma[i] * p[i]) */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2

	/* Default f = 1. */
	movsd	.Lone(%rip), %xmm5

	/* Enter the compression case only when u[i+1] < u[i]. */
	movsd	8(%r8), %xmm6
	ucomisd	64(%r8), %xmm6
	jbe	.Lstore

	/* f = max(a, min(1, (0.75 - z) / 0.50)) */
	movsd	.Lc075(%rip), %xmm0
	subsd	%xmm2, %xmm0
	divsd	.Lc050(%rip), %xmm0
	minsd	.Lone(%rip), %xmm0
	maxsd	%xmm0, %xmm4
	movapd	%xmm4, %xmm5

.Lstore:
	minsd	.Lone(%rip), %xmm5
	movsd	%xmm5, (%rdx,%rcx,8)

	addq	$56, %r8
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section .note.GNU-stack,"",@progbits
