/* trmv(long n, const double *L, const double *x, double *y)
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j],  L row-major lower-triangular.
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses only scalar SSE2, preserving the exact left-to-right floating-point
 * accumulation order of the reference loop.  No callee-saved registers
 * are touched, so no prologue/epilogue is needed.
 */
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorl	%r8d, %r8d		/* i = 0 */
	movq	%rsi, %r9		/* r9 = &L[i*n], advances one row per iter */
.Louter:
	xorpd	%xmm0, %xmm0		/* acc = 0.0 */
	xorl	%r10d, %r10d		/* j = 0 */
.Linner:				/* do-while: always runs (j = 0 <= i) */
	movsd	(%r9,%r10,8), %xmm1	/* xmm1 = L[i*n + j] */
	mulsd	(%rdx,%r10,8), %xmm1	/* xmm1 *= x[j] */
	addsd	%xmm1, %xmm0		/* acc += product */
	incq	%r10
	cmpq	%r10, %r8		/* while (i >= j) */
	jge	.Linner
	movsd	%xmm0, (%rcx,%r8,8)	/* y[i] = acc */
	incq	%r8			/* i++ */
	leaq	(%r9,%rdi,8), %r9	/* row pointer += n elements */
	cmpq	%rdi, %r8		/* while (i < n) */
	jl	.Louter
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
