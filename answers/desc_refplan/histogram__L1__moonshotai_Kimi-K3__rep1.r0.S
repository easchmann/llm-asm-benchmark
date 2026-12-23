	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* void histogram(long n=rdi, const long *data=rsi,
			  long nbins=rdx, long *hist=rcx) */

	/* clear hist: for (b = 0; b < nbins; b++) hist[b] = 0 */
	xorl	%eax, %eax		/* rax = b = 0 */
.Lclear_loop:
	cmpq	%rdx, %rax		/* b >= nbins? */
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	/* hist[b] = 0 */
	incq	%rax
	jmp	.Lclear_loop
.Lclear_done:

	/* count: for (i = 0; i < n; i++) hist[data[i]]++ */
	xorl	%eax, %eax		/* rax = i = 0 */
.Lcount_loop:
	cmpq	%rdi, %rax		/* i >= n? */
	jge	.Lcount_done
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i] */
	incq	(%rcx,%r8,8)		/* hist[data[i]]++ */
	incq	%rax
	jmp	.Lcount_loop
.Lcount_done:

	ret
	.size	histogram, .-histogram
	.section .note.GNU-stack,"",@progbits
