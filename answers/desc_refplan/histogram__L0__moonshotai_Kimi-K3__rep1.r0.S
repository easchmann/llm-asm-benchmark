	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* System V ABI: rdi = n, rsi = data, rdx = nbins, rcx = hist.
	   rax is the loop index, r8 holds the current data value.
	   Only caller-saved registers are used; no stack frame. */

	/* for (long b = 0; b < nbins; b++) hist[b] = 0;
	   nbins >= 1, so the do-while form is safe (body runs >= 1 time). */
	xorl	%eax, %eax		/* rax = b = 0 */
.Lclear:
	movq	$0, (%rcx,%rax,8)	/* hist[b] = 0 */
	incq	%rax			/* b++ */
	cmpq	%rdx, %rax		/* b - nbins */
	jl	.Lclear			/* loop while b < nbins */

	/* for (long i = 0; i < n; i++) hist[data[i]]++;
	   n >= 1, and 0 <= data[i] <= nbins-1, so the store is always
	   inside hist and no bounds check is needed. */
	xorl	%eax, %eax		/* rax = i = 0 */
.Lcount:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i] */
	incq	(%rcx,%r8,8)		/* hist[data[i]]++ */
	incq	%rax			/* i++ */
	cmpq	%rdi, %rax		/* i - n */
	jl	.Lcount			/* loop while i < n */

	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
