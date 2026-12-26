	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# Compute the end of the input before RSI becomes a moving pointer.
	leaq	(%rsi,%rdi,8), %r11

	# R8 = hist + nbins, R9 = hist + (nbins rounded down to a multiple of 4).
	leaq	(%rcx,%rdx,8), %r8
	movq	%rdx, %rax
	andq	$-4, %rax
	leaq	(%rcx,%rax,8), %r9

	# Clear four bins per iteration where possible.
	vxorps	%ymm0, %ymm0, %ymm0
	movq	%rcx, %r10
.Lzero_vector:
	cmpq	%r9, %r10
	je	.Lzero_scalar
	vmovdqu	%ymm0, (%r10)
	addq	$32, %r10
	jmp	.Lzero_vector

	# Clear the remaining zero to three bins.
.Lzero_scalar:
	cmpq	%r8, %r10
	je	.Lcount
	movq	$0, (%r10)
	addq	$8, %r10
	jmp	.Lzero_scalar

	# n >= 1, so this loop always executes at least once.
.Lcount:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %rsi
	cmpq	%r11, %rsi
	jne	.Lcount

	vzeroupper
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
