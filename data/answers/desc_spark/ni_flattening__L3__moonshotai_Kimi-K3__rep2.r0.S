	.text
	.globl	ni_flattening
	.type	ni_flattening, @function

	/*
	 * void ni_flattening(long n, const double *q, double *flat)
	 *
	 * Register usage:
	 *   rdi  = n
	 *   rsi  = pointer to physical cell i (initially q cell 0)
	 *   rdx  = current flat element
	 *   r8   = end of flat
	 *
	 * Constants are held in xmm8 through xmm15 while iterating.
	 */
	.p2align	4
ni_flattening:
	testq	%rdi, %rdi
	jle	.Lreturn

	/* End of flat: rdx + 8*n. */
	leaq	(%rdx,%rdi,8), %r8

	/* Make rsi point at the physical q slot corresponding to cell 0. */
	addq	$112, %rsi

	/* Frequently used constants. */
	movsd	.Lone(%rip), %xmm8
	xorpd	%xmm9, %xmm9
	movsd	.Lpoint85(%rip), %xmm10
	movsd	.Lpoint75(%rip), %xmm11
	movsd	.Lpoint10(%rip), %xmm12
	movsd	.Lpoint50(%rip), %xmm13
	movsd	.Ltiny(%rip), %xmm14
	movapd	.Labs_mask(%rip), %xmm15

	.p2align	4
.Lloop:
	/*
	 * Require vx(i+1) < vx(i).
	 * Compare vx(i) with vx(i+1); equal, greater, and unordered all
	 * select the non-compression value 1.0.
	 */
	movsd	8(%rsi), %xmm0
	ucomisd	64(%rsi), %xmm0
	jbe	.Lset_one

	/* d = |P(i+1) - P(i-1)| */
	movsd	88(%rsi), %xmm0
	subsd	-24(%rsi), %xmm0
	andpd	%xmm15, %xmm0
	movapd	%xmm0, %xmm2		/* Preserve d for z. */

	/* denom = max(|P(i+2) - P(i-2)|, 1.0e-99) */
	movsd	144(%rsi), %xmm3
	subsd	-80(%rsi), %xmm3
	andpd	%xmm15, %xmm3
	maxsd	%xmm14, %xmm3

	/* b = d / denom */
	divsd	%xmm3, %xmm0

	/*
	 * First candidate:
	 *   clamp(((0.85 - b) / 0.10), 0.0, 1.0)
	 */
	movapd	%xmm10, %xmm4
	subsd	%xmm0, %xmm4
	divsd	%xmm12, %xmm4
	maxsd	%xmm9, %xmm4
	minsd	%xmm8, %xmm4

	/* z = d / (gamma(i) * P(i)) */
	movsd	32(%rsi), %xmm5
	mulsd	40(%rsi), %xmm5
	movapd	%xmm2, %xmm6
	divsd	%xmm5, %xmm6

	/*
	 * Second candidate:
	 *   min(((0.75 - z) / 0.50), 1.0)
	 */
	movapd	%xmm11, %xmm7
	subsd	%xmm6, %xmm7
	divsd	%xmm13, %xmm7
	minsd	%xmm8, %xmm7

	/* Select the larger candidate and apply the final cap at 1. */
	maxsd	%xmm7, %xmm4
	minsd	%xmm8, %xmm4
	movsd	%xmm4, (%rdx)
	jmp	.Lnext

.Lset_one:
	movsd	%xmm8, (%rdx)

.Lnext:
	addq	$56, %rsi
	addq	$8, %rdx
	cmpq	%r8, %rdx
	jne	.Lloop

.Lreturn:
	ret

	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
.Lpoint85:
	.double	0.85
.Lpoint75:
	.double	0.75
.Lpoint10:
	.double	0.10
.Lpoint50:
	.double	0.50
.Ltiny:
	.double	1.0e-99

	.section	.note.GNU-stack,"",@progbits
