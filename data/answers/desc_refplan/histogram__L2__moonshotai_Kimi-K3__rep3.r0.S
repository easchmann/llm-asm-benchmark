/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * rdi = n, rsi = data, rdx = nbins, rcx = hist
 * Compute hist[b] = number of i with data[i] == b.
 * Only caller-saved registers are used (%rax, %r8).
 */
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* Clear hist[0..nbins-1] (contents are undefined on entry). */
	xorl	%eax, %eax		/* b = 0 */
	jmp	.Lclear_test
.Lclear_loop:
	movq	$0, (%rcx,%rax,8)	/* hist[b] = 0 */
	incq	%rax			/* b++ */
.Lclear_test:
	cmpq	%rdx, %rax		/* b < nbins ? */
	jb	.Lclear_loop

	/* Count: for i in [0,n): hist[data[i]]++. */
	xorl	%eax, %eax		/* i = 0 */
	jmp	.Lcount_test
.Lcount_loop:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i]; 0 <= r8 < nbins */
	incq	(%rcx,%r8,8)		/* hist[r8]++ */
	incq	%rax			/* i++ */
.Lcount_test:
	cmpq	%rdi, %rax		/* i < n ? */
	jb	.Lcount_loop

	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
