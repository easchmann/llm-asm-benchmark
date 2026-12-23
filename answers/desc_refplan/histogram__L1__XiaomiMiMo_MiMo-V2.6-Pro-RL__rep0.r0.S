/* histogram(n, data, nbins, hist)
 *   rdi = n      (number of data elements)
 *   rsi = data   (pointer to n longs, values in [0, nbins-1])
 *   rdx = nbins  (number of histogram bins)
 *   rcx = hist   (pointer to nbins longs, output)
 *
 * System V AMD64 ABI. Only caller-saved registers are used, no stack usage.
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:

	/* -----------------------------------------------------------
	 * Phase 1: zero the histogram.
	 * for (b = 0; b < nbins; b++) hist[b] = 0;
	 * ----------------------------------------------------------- */
	xorq	%rax, %rax		/* b = 0 */
	cmpq	%rdx, %rax
	jae	.Lcount_init		/* nbins == 0: nothing to do */
.Lclear:
	movq	$0, (%rcx,%rax,8)	/* hist[b] = 0 */
	incq	%rax			/* b++ */
	cmpq	%rdx, %rax
	jb	.Lclear

	/* -----------------------------------------------------------
	 * Phase 2: count occurrences.
	 * for (i = 0; i < n; i++) hist[data[i]]++;
	 * ----------------------------------------------------------- */
.Lcount_init:
	xorq	%rax, %rax		/* i = 0 */
	cmpq	%rdi, %rax
	jae	.Ldone			/* n == 0: nothing to do */
.Lcount:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i] */
	incq	(%rcx,%r8,8)		/* hist[data[i]]++ */
	incq	%rax			/* i++ */
	cmpq	%rdi, %rax
	jb	.Lcount

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
