/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 (Linux), GNU assembler, AT&T syntax.
 *   Arguments:  rdi = n, rsi = x, rdx = y
 *   Return:     xmm0 (double)
 *
 * The sum is accumulated strictly left to right (s += x[i]*y[i],
 * i = 0 .. n-1) with SSE2 scalar double arithmetic, so the result is
 * bit-for-bit identical to the plain C loop.  The loop is unrolled
 * 4x: the four products are computed first, then added in exactly
 * the original order -- since every multiply rounds independently,
 * this does not change any rounding result.  Only SSE2 is used, so
 * no CPU feature check is required.
 */
	.text
	.p2align 4
	.globl	dot
	.type	dot, @function
dot:
	xorpd	%xmm0, %xmm0		/* s = 0.0 (also the return register)  */
	movq	%rdi, %rax		/* rax = n                             */
	andq	$3, %rax		/* rax = n % 4                         */
	jz	.Lblocks

	/* --- scalar: first (n & 3) elements, in index order --- */
.Lscalar:
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1		/* p = x[i] * y[i]                     */
	addsd	%xmm1, %xmm0		/* s += p                              */
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rax
	jnz	.Lscalar

	/* --- main loop: 4 elements per iteration --- */
.Lblocks:
	movq	%rdi, %rax
	shrq	$2, %rax		/* number of full 4-element blocks     */
	jz	.Ldone
	.p2align 4
.Lblock:
	movsd	0(%rsi), %xmm1
	mulsd	0(%rdx), %xmm1		/* p0 = x[i+0] * y[i+0]                */
	movsd	8(%rsi), %xmm2
	mulsd	8(%rdx), %xmm2		/* p1 = x[i+1] * y[i+1]                */
	movsd	16(%rsi), %xmm3
	mulsd	16(%rdx), %xmm3		/* p2 = x[i+2] * y[i+2]                */
	movsd	24(%rsi), %xmm4
	mulsd	24(%rdx), %xmm4		/* p3 = x[i+3] * y[i+3]                */
	addsd	%xmm1, %xmm0		/* s += p0                             */
	addsd	%xmm2, %xmm0		/* s += p1  (exact original add order) */
	addsd	%xmm3, %xmm0		/* s += p2                             */
	addsd	%xmm4, %xmm0		/* s += p3                             */
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$1, %rax
	jnz	.Lblock
.Ldone:
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
