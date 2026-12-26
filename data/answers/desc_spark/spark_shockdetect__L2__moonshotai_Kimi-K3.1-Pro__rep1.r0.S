	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * Arguments:
 *   %rdi  = n
 *   %rsi  = q
 *   %xmm0 = tiny
 *   %rdx  = shock
 *
 * During the loop, %rsi points to cell i-1.  Thus cells i-1, i, i+1
 * begin at offsets 0, 56, and 112 bytes from %rsi, respectively.
 */
spark_shockdetect:
.Lloop:
	/* Load the three pressures. */
	movsd	32(%rsi), %xmm1		/* p_{i-1} */
	movsd	88(%rsi), %xmm2		/* p_i */
	movsd	144(%rsi), %xmm3	/* p_{i+1} */

	/* Form 0.5 * min(p_{i-1}, p_i, p_{i+1}). */
	movsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4
	mulsd	.Lhalf(%rip), %xmm4

	/* G = abs(0.5 * (p_{i+1} - p_{i-1})). */
	movsd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	andpd	.Labs_mask(%rip), %xmm5

	/* D = 0.5 * (u_{i+1} - u_{i-1}). */
	movsd	120(%rsi), %xmm6
	subsd	8(%rsi), %xmm6
	mulsd	.Lhalf(%rip), %xmm6

	/* c_{i-1} = sqrt(gamma * p / max(rho, tiny)). */
	movsd	0(%rsi), %xmm8
	maxsd	%xmm0, %xmm8
	movsd	40(%rsi), %xmm7
	mulsd	%xmm1, %xmm7
	divsd	%xmm8, %xmm7
	sqrtsd	%xmm7, %xmm7

	/* c_i, immediately folded into the running minimum. */
	movsd	56(%rsi), %xmm8
	maxsd	%xmm0, %xmm8
	movsd	96(%rsi), %xmm9
	mulsd	%xmm2, %xmm9
	divsd	%xmm8, %xmm9
	sqrtsd	%xmm9, %xmm9
	minsd	%xmm9, %xmm7

	/* c_{i+1}, also folded into the running minimum. */
	movsd	112(%rsi), %xmm8
	maxsd	%xmm0, %xmm8
	movsd	152(%rsi), %xmm9
	mulsd	%xmm3, %xmm9
	divsd	%xmm8, %xmm9
	sqrtsd	%xmm9, %xmm9
	minsd	%xmm9, %xmm7

	/* First condition: G >= 0.5 * p_min. */
	ucomisd	%xmm4, %xmm5
	jb	.Lno_shock

	/* Second condition: D <= -0.1 * c_min. */
	movsd	%xmm7, %xmm9
	mulsd	.Lnegative_tenth(%rip), %xmm9
	ucomisd	%xmm6, %xmm9
	jb	.Lno_shock

	movq	$1, (%rdx)
	jmp	.Lnext

.Lno_shock:
	movq	$0, (%rdx)

.Lnext:
	addq	$56, %rsi
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5
.Lnegative_tenth:
	.double	-0.1

	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0xffffffffffffffff

	.section	.note.GNU-stack,"",@progbits
