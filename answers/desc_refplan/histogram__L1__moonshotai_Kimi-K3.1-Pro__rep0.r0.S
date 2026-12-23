	.text
	.globl histogram
	.type histogram, @function
histogram:
	/* Clear hist[0 .. nbins-1]. */
	xorl	%eax, %eax
.Lclear_loop:
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jb	.Lclear_loop

	/* Count the data values. */
	xorl	%eax, %eax
.Lcount_loop:
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lcount_loop

	ret
	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
