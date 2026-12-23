	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* Arguments (System V):
	 *   rdi = n
	 *   rsi = data
	 *   rdx = nbins
	 *   rcx = hist
	 * rax = loop index, r8 = current data value.
	 * Only caller-saved registers are used; n and nbins are >= 1,
	 * so both loops are entered at least once.
	 */

	/* for (long b = 0; b < nbins; b++) hist[b] = 0; */
	xorl	%eax, %eax
.Lzero_loop:
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jl	.Lzero_loop

	/* for (long i = 0; i < n; i++) hist[data[i]]++; */
	xorl	%eax, %eax
.Lcount_loop:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i] */
	incq	(%rcx,%r8,8)		/* hist[r8]++ */
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lcount_loop

	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
