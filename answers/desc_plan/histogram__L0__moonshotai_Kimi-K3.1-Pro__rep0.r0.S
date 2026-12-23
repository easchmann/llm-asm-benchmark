	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	vpxor	%ymm0, %ymm0, %ymm0

	# R8 = floor(nbins / 4), R9 = current hist pointer.
	movq	%rdx, %r8
	shrq	$2, %r8
	movq	%rcx, %r9
	testq	%r8, %r8
	jz	.Lclear_tail_setup

	# Clear four bins per iteration.
.Lclear_vector:
	vmovdqu	%ymm0, (%r9)
	addq	$32, %r9
	decq	%r8
	jnz	.Lclear_vector

.Lclear_tail_setup:
	# Clear the remaining nbins % 4 bins.
	movq	%rdx, %rax
	andq	$3, %rax
	testq	%rax, %rax
	jz	.Lhistogram_setup

.Lclear_tail:
	movq	$0, (%r9)
	addq	$8, %r9
	decq	%rax
	jnz	.Lclear_tail

.Lhistogram_setup:
	xorl	%r8d, %r8d		# i = 0; n >= 1

.Lhistogram_loop:
	movq	(%rsi,%r8,8), %r9	# bin = data[i]
	incq	(%rcx,%r9,8)		# hist[bin]++
	incq	%r8
	cmpq	%rdi, %r8
	jne	.Lhistogram_loop

	vzeroupper
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
