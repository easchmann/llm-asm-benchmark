	.text
	.p2align 4
	.globl histogram
	.type histogram, @function
histogram:
	/* Clear hist[0 .. nbins-1], two bins per iteration. */
	pxor	%xmm0, %xmm0
	movq	%rcx, %r8
	movq	%rdx, %r9
	shrq	$1, %r9
	testq	%r9, %r9
	jz	.Lclear_tail

.Lclear_loop:
	movdqu	%xmm0, (%r8)
	addq	$16, %r8
	decq	%r9
	jnz	.Lclear_loop

.Lclear_tail:
	testq	$1, %rdx
	jz	.Lcount_setup
	movq	$0, (%r8)

.Lcount_setup:
	/* Scan data exactly once and increment the selected bin. */
	movq	%rsi, %r8
	movq	%rdi, %r9

.Lcount_loop:
	movq	(%r8), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %r8
	decq	%r9
	jnz	.Lcount_loop

	ret
	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
