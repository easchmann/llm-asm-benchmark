	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.Lhalf:
	.double	0.5
.Lneg_point_one:
	.double	-0.1

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	/*
	 * rdi = n, rsi = q, rdx = shock, xmm0 = tiny.
	 * rsi points to the three-cell group's leftmost cell (cell i-1).
	 */
.Lloop:
	/* Minimum pressure among cells i-1, i, and i+1. */
	movsd	32(%rsi), %xmm1		/* pressure(i-1) */
	minsd	88(%rsi), %xmm1		/* pressure(i) */
	minsd	144(%rsi), %xmm1	/* pressure(i+1) */

	/* First test: 0.5*abs(pR-pL) >= 0.5*pmin. */
	movsd	144(%rsi), %xmm2
	subsd	32(%rsi), %xmm2
	andpd	.Labs_mask(%rip), %xmm2
	mulsd	.Lhalf(%rip), %xmm2
	mulsd	.Lhalf(%rip), %xmm1
	ucomisd	%xmm1, %xmm2
	jb	.Lnot_shock

	/* Sound speed of cell i-1. */
	movsd	0(%rsi), %xmm5		/* density */
	maxsd	%xmm0, %xmm5		/* use tiny if density < tiny */
	movsd	40(%rsi), %xmm6		/* gamma */
	mulsd	32(%rsi), %xmm6		/* gamma * pressure */
	divsd	%xmm5, %xmm6
	sqrtsd	%xmm6, %xmm6

	/* Sound speed of cell i, retaining the minimum so far. */
	movsd	56(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	movsd	96(%rsi), %xmm7
	mulsd	88(%rsi), %xmm7
	divsd	%xmm5, %xmm7
	sqrtsd	%xmm7, %xmm7
	minsd	%xmm7, %xmm6

	/* Sound speed of cell i+1, completing the minimum. */
	movsd	112(%rsi), %xmm5
	maxsd	%xmm0, %xmm5
	movsd	152(%rsi), %xmm7
	mulsd	144(%rsi), %xmm7
	divsd	%xmm5, %xmm7
	sqrtsd	%xmm7, %xmm7
	minsd	%xmm7, %xmm6

	/*
	 * Second test:
	 *   0.5*(uR-uL) <= -0.1*cmin.
	 * The reversed comparison makes JB reject both "greater than"
	 * and unordered results.
	 */
	movsd	120(%rsi), %xmm7	/* x-velocity(i+1) */
	subsd	8(%rsi), %xmm7		/* x-velocity(i-1) */
	mulsd	.Lhalf(%rip), %xmm7
	mulsd	.Lneg_point_one(%rip), %xmm6
	ucomisd	%xmm7, %xmm6
	jb	.Lnot_shock

	movq	$1, (%rdx)
	jmp	.Lnext

.Lnot_shock:
	movq	$0, (%rdx)

.Lnext:
	addq	$56, %rsi		/* advance q by one cell */
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .note.GNU-stack,"",@progbits
