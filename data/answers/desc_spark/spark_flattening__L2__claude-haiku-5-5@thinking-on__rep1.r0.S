/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Sliding-window evaluation: f_j is computed once for each j = -1 .. n,
 * and the three most recent values (f_{i-1}, f_i, f_{i+1}) are kept in
 * xmm8, xmm9 and xmm5 so that flat[i] = min(f_{i-1}, f_i, f_{i+1}).
 *
 * Cell k starts at q + 56*(k+3). With r8 pointing at cell j:
 *   P(j+1) = 88(r8)   P(j-1) = -24(r8)
 *   P(j+2) = 144(r8)  P(j-2) = -80(r8)
 *   U(j+1) = 64(r8)   U(j-1) = -48(r8)
 *   P(j)   = 32(r8)   gamma(j) = 40(r8)
 *
 * Only SSE2 scalar instructions are used. No external calls, no stack use,
 * and no callee-saved registers are touched.
 */

	.section .rodata
	.align 16
absmask:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
eta:		.double 1e-99
c1:		.double 1.0
c05:		.double 0.5
c085:		.double 0.85
c075:		.double 0.75
cda:		.quad 0x3FB9999999999998	/* double(0.85 - 0.75) exactly */
czero:		.double 0.0

	.text
	.globl spark_flattening
	.type spark_flattening, @function

/*
 * COMPF: computes f_j for the cell whose pointer is in %r8 (j = cell index).
 * Result is left in %xmm5. Clobbers %xmm0-%xmm7.
 */
	.macro COMPF
	/* dp = |p(j+1) - p(j-1)| */
	movsd	88(%r8), %xmm0
	subsd	-24(%r8), %xmm0
	andpd	absmask(%rip), %xmm0

	/* b = dp / max(eta, |p(j+2) - p(j-2)|) */
	movsd	144(%r8), %xmm1
	subsd	-80(%r8), %xmm1
	andpd	absmask(%rip), %xmm1
	maxsd	eta(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* xmm2 = b */

	/* Z = dp / (gamma(j) * p(j)) */
	movsd	40(%r8), %xmm3
	mulsd	32(%r8), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			/* xmm4 = Z */

	/* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
	movsd	c085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	cda(%rip), %xmm5
	minsd	c1(%rip), %xmm5
	maxsd	czero(%rip), %xmm5		/* xmm5 = a */

	/* if u(j+1) < u(j-1): f = max(a, clamp((0.75 - Z)/0.5)); else f = 1 */
	movsd	64(%r8), %xmm6
	ucomisd	-48(%r8), %xmm6
	jae	7f

	movsd	c075(%rip), %xmm7
	subsd	%xmm4, %xmm7
	divsd	c05(%rip), %xmm7
	minsd	c1(%rip), %xmm7
	maxsd	czero(%rip), %xmm7
	maxsd	%xmm7, %xmm5
	jmp	8f
7:
	movsd	c1(%rip), %xmm5
8:
	.endm

spark_flattening:
	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdx, %r9			/* r9  = flat output pointer */
	mov	%rdi, %r10			/* r10 = remaining count */

	/* f_{-1} -> xmm8 (cell -1 is at q + 112) */
	lea	112(%rsi), %r8
	COMPF
	movapd	%xmm5, %xmm8

	/* f_0 -> xmm9 (cell 0 is at q + 168) */
	lea	168(%rsi), %r8
	COMPF
	movapd	%xmm5, %xmm9

	/* r8 = cell 1 (q + 224); each iteration computes f_{i+1} */
	lea	224(%rsi), %r8

.Lloop:
	COMPF				/* xmm5 = f_{i+1} */

	movapd	%xmm8, %xmm6
	minsd	%xmm9, %xmm6
	minsd	%xmm5, %xmm6
	movsd	%xmm6, (%r9)			/* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */

	movapd	%xmm9, %xmm8
	movapd	%xmm5, %xmm9

	add	$8, %r9
	add	$56, %r8
	dec	%r10
	jnz	.Lloop

.Ldone:
	ret

	.size spark_flattening, .-spark_flattening

	.section .note.GNU-stack,"",@progbits
