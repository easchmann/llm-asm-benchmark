/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 arguments:
 *   %rdi = n
 *   %rsi = data
 *   %rdx = nbins
 *   %rcx = hist
 */

	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	/* Save arguments in callee-clobbered-but-unused registers,
	   since rep stosq overwrites rdi, rcx and rax. */
	movq	%rdi, %r8		/* r8  = n      */
	movq	%rsi, %r9		/* r9  = data   */
	movq	%rcx, %r10		/* r10 = hist   */

	/* Zero hist[0 .. nbins-1]. */
	movq	%rcx, %rdi		/* rdi = hist   */
	movq	%rdx, %rcx		/* rcx = nbins  */
	xorl	%eax, %eax		/* rax = 0      */
	cld				/* ensure forward direction */
	rep stosq

	/* for (i = 0; i < n; i++) hist[data[i]]++; */
	xorl	%ecx, %ecx		/* rcx = i = 0 */
	testq	%r8, %r8
	jle	.Ldone

.Lloop:
	movq	(%r9,%rcx,8), %rax	/* rax = data[i]          */
	addq	$1, (%r10,%rax,8)	/* hist[data[i]] += 1     */
	incq	%rcx
	cmpq	%r8, %rcx
	jl	.Lloop

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
