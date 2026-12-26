	.text
	.p2align 4
	.globl spark_flattening
	.type spark_flattening, @function
spark_flattening:
	/*
	 * rdi = n, rsi = q, rdx = flat
	 *
	 * Iterate over j = -1, ..., n.  r8 points to the start of cell j.
	 * xmm8 and xmm9 hold f_{j-2} and f_{j-1}, respectively.
	 * Once j >= 1, these together with the newly computed f_j give
	 * flat[j-1].
	 */
	leaq	112(%rsi), %r8		/* cell -1: q + 2 * 56 */
	movq	$-1, %rcx
	leaq	2(%rdi), %r9		/* n + 2 values of f_j */

	/* The exactly rounded double result of 0.85 - 0.75. */
	movsd	.LC_085(%rip), %xmm10
	subsd	.LC_075(%rip), %xmm10

.Lf_loop:
	/*
	 * The nontrivial expression is needed only when u_{j+1} < u_{j-1}.
	 * Compare in the opposite direction so that unordered comparisons,
	 * like an ordered C comparison, select f_j = 1.
	 */
	movsd	-48(%r8), %xmm1		/* u_{j-1} */
	ucomisd	64(%r8), %xmm1		/* compare u_{j-1} with u_{j+1} */
	ja	.Lshock

	movsd	.LC_one(%rip), %xmm0
	jmp	.Lhave_f

.Lshock:
	/* Delta p_j = abs(p_{j+1} - p_{j-1}). */
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	.LC_abs_mask(%rip), %xmm0

	/* Denominator of b_j. */
	movsd	144(%r8), %xmm1		/* p_{j+2} */
	subsd	-80(%r8), %xmm1		/* p_{j-2} */
	andpd	.LC_abs_mask(%rip), %xmm1
	maxsd	.LC_eta(%rip), %xmm1

	/* b_j, followed by (0.85 - b_j) / (0.85 - 0.75). */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	.LC_085(%rip), %xmm1
	subsd	%xmm2, %xmm1
	divsd	%xmm10, %xmm1

	/* a_j = max(0, min(1, ...)). */
	minsd	.LC_one(%rip), %xmm1
	maxsd	.LC_zero(%rip), %xmm1

	/* Z_j = Delta p_j / (gamma_j * p_j). */
	movsd	32(%r8), %xmm2
	mulsd	40(%r8), %xmm2
	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3

	/* min(1, (0.75 - Z_j) / 0.5). */
	movsd	.LC_075(%rip), %xmm2
	subsd	%xmm3, %xmm2
	divsd	.LC_05(%rip), %xmm2
	minsd	.LC_one(%rip), %xmm2

	/* f_j = max(a_j, ...), returned in xmm0. */
	maxsd	%xmm2, %xmm1
	movapd	%xmm1, %xmm0

.Lhave_f:
	testq	%rcx, %rcx
	jle	.Lno_output

	/* flat[j-1] = min(f_{j-2}, f_{j-1}, f_j). */
	movapd	%xmm8, %xmm1
	minsd	%xmm9, %xmm1
	minsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx)
	addq	$8, %rdx

.Lno_output:
	movapd	%xmm9, %xmm8
	movapd	%xmm0, %xmm9

	addq	$56, %r8
	incq	%rcx
	decq	%r9
	jnz	.Lf_loop

	ret
	.size spark_flattening, .-spark_flattening

	.section .rodata
	.p2align 4
.LC_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.LC_zero:
	.double	0.0
.LC_one:
	.double	1.0
.LC_eta:
	.double	1.0e-99
.LC_085:
	.double	0.85
.LC_075:
	.double	0.75
.LC_05:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
