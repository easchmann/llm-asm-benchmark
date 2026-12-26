/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n   (long, n >= 1)
 *   rsi = x   (const double *)
 *   rdx = y   (const double *)
 *   result returned in xmm0
 *
 * Computes s = sum_{i=0}^{n-1} x[i] * y[i] with the same sequential
 * floating-point ordering as the C source, so the result is bit-exact.
 * Uses only SSE2 scalar instructions; calls nothing.
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	xorpd	%xmm0, %xmm0		# s = 0.0  (xorpd has 2 operands)
	testq	%rdi, %rdi
	jle	.Ldone			# nothing to do if n <= 0 (not required, but safe)
.Lloop:
	movsd	(%rsi), %xmm1		# xmm1 = x[i]
	mulsd	(%rdx), %xmm1		# xmm1 = x[i] * y[i]
	addsd	%xmm1, %xmm0		# s += x[i] * y[i]
	addq	$8, %rsi		# advance x
	addq	$8, %rdx		# advance y
	subq	$1, %rdi		# i++
	jne	.Lloop
.Ldone:
	ret
	.size	dot, .-dot
	.section .note.GNU-stack,"",@progbits
