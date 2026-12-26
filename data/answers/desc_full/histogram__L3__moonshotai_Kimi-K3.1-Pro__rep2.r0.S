	.text
	.p2align 4
	.globl histogram
	.type histogram, @function
histogram:
	# Zero hist[0..nbins-1].
	movq	%rcx, %r8
.Lzero_hist:
	movq	$0, (%r8)
	addq	$8, %r8
	decq	%rdx
	jne	.Lzero_hist

	# Count each data value. Values are guaranteed to be valid bin indices.
.Lcount:
	movq	(%rsi), %rax
	incq	(%rcx, %rax, 8)
	addq	$8, %rsi
	decq	%rdi
	jne	.Lcount

	ret
	.size histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
