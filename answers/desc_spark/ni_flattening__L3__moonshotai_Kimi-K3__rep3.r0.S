	.text
	.p2align 4
	.globl	ni_flattening
	.type	ni_flattening, @function

ni_flattening:
	movq	%rsi, %rax
	xorl	%ecx, %ecx

.Lloop:
	/* If vx(i) <= vx(i+1), the coefficient is 1. */
	movsd	120(%rax), %xmm7
	ucomisd	176(%rax), %xmm7
	ja	.Lcompute_flat

	movsd	.Lc_one(%rip), %xmm0
	jmp	.Lstore

.Lcompute_flat:
	/* d = abs(p(i+1) - p(i-1)) */
	movsd	200(%rax), %xmm0
	subsd	88(%rax), %xmm0
	andpd	.Labs_mask(%rip), %xmm0
	movapd	%xmm0, %xmm4

	/* b = d / max(abs(p(i+2) - p(i-2)), 1e-99) */
	movsd	256(%rax), %xmm1
	subsd	32(%rax), %xmm1
	andpd	.Labs_mask(%rip), %xmm1
	maxsd	.Lc_1em99(%rip), %xmm1
	divsd	%xmm1, %xmm0

	/* First candidate: clamp((0.85-b)/0.10, 0, 1) */
	movsd	.Lc_085(%rip), %xmm5
	subsd	%xmm0, %xmm5
	divsd	.Lc_010(%rip), %xmm5
	maxsd	.Lc_zero(%rip), %xmm5
	minsd	.Lc_one(%rip), %xmm5

	/* z = d/(gamma(i)*p(i)) */
	movsd	144(%rax), %xmm3
	mulsd	152(%rax), %xmm3
	divsd	%xmm3, %xmm4

	/* Second candidate: min((0.75-z)/0.50, 1) */
	movsd	.Lc_075(%rip), %xmm6
	subsd	%xmm4, %xmm6
	divsd	.Lc_050(%rip), %xmm6
	minsd	.Lc_one(%rip), %xmm6

	/* Take the larger candidate and apply the final cap. */
	maxsd	%xmm5, %xmm6
	minsd	.Lc_one(%rip), %xmm6
	movapd	%xmm6, %xmm0

.Lstore:
	movsd	%xmm0, (%rdx,%rcx,8)
	addq	$1, %rcx
	addq	$56, %rax
	cmpq	%rdi, %rcx
	jb	.Lloop

	ret

	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0
.Lc_zero:
	.double	0.0
.Lc_one:
	.double	1.0
.Lc_1em99:
	.double	1.0e-99
.Lc_085:
	.double	0.85
.Lc_010:
	.double	0.10
.Lc_075:
	.double	0.75
.Lc_050:
	.double	0.50

	.section	.note.GNU-stack,"",@progbits
