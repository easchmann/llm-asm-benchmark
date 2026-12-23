/* axpy: y[i] = a * x[i] + y[i],  i = 0 .. n-1
 *
 * System V AMD64 ABI:
 *   %rdi = n          (element count, >= 1)
 *   %xmm0 = a         (double scalar)
 *   %rsi = x          (const double *, n elements)
 *   %rdx = y          (double *, in/out, n elements, does not alias x)
 *
 * Implementation notes:
 *  - Uses only SSE2 instructions (guaranteed baseline for x86-64).
 *  - Main loop processes 4 doubles per iteration (2 x movupd pairs),
 *    and decrements n by 4 and pointers by 32 bytes to match.
 *  - Falls back to a 2-wide vector step, then a scalar step for tails.
 *  - 'a' is broadcast into %xmm4 (full 2-lane vector) once at entry.
 */

	.section .note.GNU-stack,"",@progbits

	.text
	.globl axpy
	.type  axpy, @function
axpy:
	/* Guard against n <= 0 (spec says n >= 1, but stay safe). */
	testq	%rdi, %rdi
	jle	.Lend

	/* Broadcast the scalar 'a' into both lanes of %xmm4.
	   Note %xmm0 must be copied before it is used as a scratch reg. */
	movsd	%xmm0, %xmm4
	unpcklpd %xmm4, %xmm4		/* %xmm4 = [ a, a ] */

.Lloop4:
	/* Process 4 doubles per iteration. */
	cmpq	$4, %rdi
	jl	.Ltail2

	movupd	0(%rsi), %xmm0		/* x[i+0..1] */
	movupd	0(%rdx), %xmm1		/* y[i+0..1] */
	movupd	16(%rsi), %xmm2		/* x[i+2..3] */
	movupd	16(%rdx), %xmm3		/* y[i+2..3] */

	mulpd	%xmm4, %xmm0		/* a * x[i+0..1] */
	mulpd	%xmm4, %xmm2		/* a * x[i+2..3] */
	addpd	%xmm1, %xmm0		/* + y[i+0..1]   */
	addpd	%xmm3, %xmm2		/* + y[i+2..3]   */

	movupd	%xmm0, 0(%rdx)
	movupd	%xmm2, 16(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	jmp	.Lloop4

.Ltail2:
	/* Handle one remaining pair of doubles (n is 0..3 here). */
	cmpq	$2, %rdi
	jl	.Ltail1

	movupd	0(%rsi), %xmm0
	movupd	0(%rdx), %xmm1
	mulpd	%xmm4, %xmm0
	addpd	%xmm1, %xmm0
	movupd	%xmm0, 0(%rdx)

	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rdi

.Ltail1:
	/* Handle the last remaining element, if any. */
	testq	%rdi, %rdi
	jz	.Lend

	movsd	0(%rsi), %xmm0
	movsd	0(%rdx), %xmm1
	mulsd	%xmm4, %xmm0		/* using low lane of broadcast 'a' */
	addsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%rdx)

.Lend:
	ret
	.size	axpy, . - axpy
