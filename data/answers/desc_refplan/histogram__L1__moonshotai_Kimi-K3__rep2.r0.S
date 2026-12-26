/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* --- Pass 1: zero out hist[0 .. nbins-1] --- */
	xorq	%rax, %rax		/* rax = b = 0 */
.Lclear:
	movq	$0, (%rcx,%rax,8)	/* hist[b] = 0 */
	incq	%rax			/* b++ */
	cmpq	%rdx, %rax		/* b < nbins ? */
	jb	.Lclear

	/* --- Pass 2: count occurrences --- */
	xorq	%rax, %rax		/* rax = i = 0 */
.Lcount:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i]  (0 <= r8 < nbins) */
	incq	(%rcx,%r8,8)		/* hist[r8] += 1 */
	incq	%rax			/* i++ */
	cmpq	%rdi, %rax		/* i < n ? */
	jb	.Lcount

	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
