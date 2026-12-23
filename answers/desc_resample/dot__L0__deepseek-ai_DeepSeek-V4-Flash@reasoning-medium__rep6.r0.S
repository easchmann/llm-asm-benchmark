/* dot product of two double arrays.
   long n, const double *x, const double *y
   returns sum_{i=0}^{n-1} x[i] * y[i] */

	.text
	.globl	dot
	.type	dot, @function
dot:
	/* zero the accumulator (also sets upper halves to zero) */
	vxorpd	%ymm0, %ymm0, %ymm0

	/* index i = 0 */
	xorl	%eax, %eax

	/* rcx = n / 4 */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	testq	%rcx, %rcx
	jz	.Lscalar		/* if n < 4, go to scalar loop */

.Lvector:
	/* load 4 doubles from x[i] and y[i], multiply, accumulate */
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	decq	%rcx
	jnz	.Lvector

	/* reduce the 4 partial sums in ymm0 to a scalar in xmm0[0] */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes now hold the total */

.Lscalar:
	/* handle the remaining 0..3 elements with scalar operations */
	cmpq	%rdi, %rax
	jge	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar

.Ldone:
	/* clear upper parts of YMM registers to avoid transition penalty */
	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
