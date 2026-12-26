/* axpy: y[i] += a * x[i] for i in [0, n)
 *
 * System V AMD64 calling convention:
 *   rdi  = n (long, n >= 1)
 *   xmm0 = a (double)
 *   rsi  = x (const double *)
 *   rdx  = y (double *, in/out)
 *
 * Only caller-saved registers are clobbered (rax, rcx, ymm0, ymm1),
 * so nothing is saved and the stack is not touched.
 *
 * Register use:
 *   rcx  = element index i
 *   rax  = n rounded down to a multiple of 4 (end of vector part)
 *   ymm0 = a broadcast to all four lanes (low lane is still a)
 *   ymm1 = temporary
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & -4 */

	vunpcklpd	%xmm0, %xmm0, %xmm0	/* xmm0 = [a, a] */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* ymm0 = [a, a, a, a] */

	xorl	%ecx, %ecx			/* i = 0 */

	/* Vector part: four doubles per iteration.
	 * Condition is tested before the first iteration, so this
	 * loop is skipped entirely when n < 4 (rax == 0). */
	cmpq	%rax, %rcx
	jge	.Lscalar_test
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* load x[i..i+3]  */
	vmulpd	%ymm0, %ymm1, %ymm1		/* a * x[i..i+3]   */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* + y[i..i+3]     */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* store y[i..i+3] */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvector

	/* Scalar part: handles the remaining n mod 4 elements
	 * (or everything when n < 4). Tested before first use. */
.Lscalar_test:
	cmpq	%rdi, %rcx
	jge	.Ldone
.Lscalar:
	vmovsd	(%rsi,%rcx,8), %xmm1		/* load x[i]  */
	vmulsd	%xmm0, %xmm1, %xmm1		/* a * x[i]   */
	vaddsd	(%rdx,%rcx,8), %xmm1, %xmm1	/* + y[i]     */
	vmovsd	%xmm1, (%rdx,%rcx,8)		/* store y[i] */
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
