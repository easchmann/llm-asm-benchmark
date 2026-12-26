	.section .rodata
	.p2align 3
.Lone:
	.double 1.0
.Lzero:
	.double 0.0
.Ltiny:
	.double 1.0e-99
.Lc085:
	.double 0.85
	/* Exactly 0.85 - 0.75 when evaluated in double precision. */
.Lscale:
	.quad	0x3fb9999999999998
.Lc075:
	.double 0.75
.Lhalf:
	.double 0.5
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.text
	.p2align 4
	.globl	spark_flattening
	.type	spark_flattening, @function
spark_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	/*
	 * r8 points to Q(ii, DENS), i.e. q + 56 * (ii + 3).
	 * Initially i = 0 and ii = i - 1 = -1.
	 */
	leaq	112(%rsi), %r8

.Louter:
	movsd	.Lone(%rip), %xmm0		/* m = 1.0 */
	movl	$3, %ecx

.Linner:
	/* dp = Q(ii + 1, PRES) - Q(ii - 1, PRES) */
	movsd	88(%r8), %xmm1
	subsd	-24(%r8), %xmm1

	/* dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES) */
	movsd	144(%r8), %xmm2
	subsd	-80(%r8), %xmm2

	/* Absolute values of dp and dp2. */
	andpd	.Labs_mask(%rip), %xmm1
	andpd	.Labs_mask(%rip), %xmm2

	/* z = ad / (Q(ii, GAMC) * Q(ii, PRES)) */
	movapd	%xmm1, %xmm3
	movsd	40(%r8), %xmm5
	mulsd	32(%r8), %xmm5
	divsd	%xmm5, %xmm3

	/* beta = ad / max(ad2, 1e-99), using the C comparison semantics. */
	movsd	.Ltiny(%rip), %xmm5
	ucomisd	%xmm5, %xmm2
	ja	.Lhave_beta_denominator
	movapd	%xmm5, %xmm2
.Lhave_beta_denominator:
	divsd	%xmm2, %xmm1		/* xmm1 = beta */

	/* f = (0.85 - beta) / (0.85 - 0.75) */
	movsd	.Lc085(%rip), %xmm4
	subsd	%xmm1, %xmm4
	divsd	.Lscale(%rip), %xmm4

	/* Clamp f first to at most 1, then to at least 0. */
	minsd	.Lone(%rip), %xmm4
	maxsd	.Lzero(%rip), %xmm4

	/*
	 * Test Q(ii + 1, VELX) < Q(ii - 1, VELX) by testing
	 * the ordered reverse comparison Q(ii - 1) > Q(ii + 1).
	 */
	movsd	-48(%r8), %xmm5
	ucomisd	64(%r8), %xmm5
	ja	.Lcompression

	movsd	.Lone(%rip), %xmm4		/* f = 1.0 */
	jmp	.Lmerge_inner

.Lcompression:
	/* fz = (0.75 - z) / (0.75 - 0.25) */
	movsd	.Lc075(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.Lhalf(%rip), %xmm6
	minsd	.Lone(%rip), %xmm6		/* fz = min(fz, 1.0) */
	maxsd	%xmm6, %xmm4		/* f = f > fz ? f : fz */

.Lmerge_inner:
	minsd	%xmm4, %xmm0		/* m = m < f ? m : f */

	addq	$56, %r8			/* Advance to the next ii. */
	decl	%ecx
	jnz	.Linner

	movsd	%xmm0, (%rdx)
	addq	$8, %rdx

	/* Three inner advances followed by this give one net cell advance. */
	subq	$112, %r8
	decq	%rdi
	jnz	.Louter

.Ldone:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .note.GNU-stack,"",@progbits
