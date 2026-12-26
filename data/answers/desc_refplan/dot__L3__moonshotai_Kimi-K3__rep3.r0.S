/* double dot(long n, const double *x, const double *y)
 *
 * System V calling convention:
 *   n   in rdi
 *   x   in rsi
 *   y   in rdx
 *   result returned in xmm0
 *
 * Only caller-saved registers are used; no calls are made.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4: count handled by the vector loop */
	xorl	%ecx, %ecx		/* rcx = i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* ymm0 = four-lane accumulator = 0.0 */

	/* Vector loop: process 4 doubles per iteration while i < (n & -4). */
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* ymm1 = x[i..i+3] * y[i..i+3] */
	vaddpd	%ymm1, %ymm0, %ymm0		/* accumulate lane-wise */
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

	/* Horizontal reduction: ymm0 -> scalar sum in low lane of xmm0. */
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = high 128 bits of ymm0 */
	vaddpd	%xmm1, %xmm0, %xmm0		/* lane0+lane2, lane1+lane3 */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1 low = xmm0 high lane */
	vaddsd	%xmm1, %xmm0, %xmm0		/* total now in low lane of xmm0 */
	vzeroupper				/* clears upper 128 bits, keeps xmm0 */

	/* Scalar loop: handle the remaining n mod 4 elements while i < n.
	 * (Computes the whole sum when n < 4, since the accumulator is 0.)
	 */
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		/* xmm1 = x[i] */
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* xmm1 = x[i] * y[i] */
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop
.Ldone:
	ret					/* result is in xmm0 */
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
