	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
	.double	1.0e-99
.Lf_denominator:
	/* Double-precision result of 0.85 - 0.75. */
	.quad	0x3fb9999999999998
.Lc085:
	.double	0.85
.Lc075:
	.double	0.75
.Lone:
	.double	1.0

	.text
	.p2align	4
	.globl	spark_flattening
	.type	spark_flattening, @function

/*
 * Evaluate f(ii), with %r8 pointing to the first double of cell ii.
 * The result is written to %xmm\out.  XMM0-XMM2 are used as temporaries.
 */
	.macro	EVAL_F out
	movsd	88(%r8), %xmm0		/* Q(ii + 1, PRES) */
	subsd	-24(%r8), %xmm0		/* dp */
	andpd	.Labs_mask(%rip), %xmm0	/* ad, later z */

	movsd	144(%r8), %xmm1		/* Q(ii + 2, PRES) */
	subsd	-80(%r8), %xmm1		/* dp2 */
	andpd	.Labs_mask(%rip), %xmm1	/* ad2 */
	maxsd	.Ltiny(%rip), %xmm1

	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* beta */

	movsd	40(%r8), %xmm1		/* Q(ii, GAMC) */
	mulsd	32(%r8), %xmm1		/* gamma * pressure */
	divsd	%xmm1, %xmm0		/* z */

	movsd	.Lc085(%rip), %xmm\out
	subsd	%xmm2, %xmm\out
	divsd	.Lf_denominator(%rip), %xmm\out
	minsd	.Lone(%rip), %xmm\out
	pxor	%xmm1, %xmm1
	maxsd	%xmm1, %xmm\out

	/* Branch exactly when Q(ii + 1, VELX) < Q(ii - 1, VELX). */
	movsd	-48(%r8), %xmm1
	ucomisd	64(%r8), %xmm1
	ja	1f

	movsd	.Lone(%rip), %xmm\out
	jmp	2f

1:
	movsd	.Lc075(%rip), %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm1		/* divide by 0.75 - 0.25 */
	minsd	.Lone(%rip), %xmm1
	maxsd	%xmm1, %xmm\out
2:
	.endm

spark_flattening:
	/*
	 * f(ii) does not depend on the outer-loop index.  Keep a sliding
	 * window: XMM8 = f(i-1), XMM9 = f(i), and evaluate f(i+1) into XMM10.
	 * Initially %r8 addresses cell -1.
	 */
	leaq	112(%rsi), %r8
	EVAL_F	8
	addq	$56, %r8
	EVAL_F	9
	addq	$56, %r8

.Loutput_loop:
	EVAL_F	10

	movsd	.Lone(%rip), %xmm11
	minsd	%xmm8, %xmm11
	minsd	%xmm9, %xmm11
	minsd	%xmm10, %xmm11
	movsd	%xmm11, (%rdx)

	movapd	%xmm9, %xmm8
	movapd	%xmm10, %xmm9
	addq	$56, %r8
	addq	$8, %rdx
	decq	%rdi
	jne	.Loutput_loop

	ret
	.size	spark_flattening, .-spark_flattening

	.section	.note.GNU-stack,"",@progbits
