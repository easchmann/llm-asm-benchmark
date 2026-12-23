	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# R8 = number of histogram elements left to clear.
	# R9 = current histogram-clearing pointer.
	movq	%rdx, %r8
	movq	%rcx, %r9
	vpxor	%ymm0, %ymm0, %ymm0

.Lclear_vector:
	cmpq	$4, %r8
	jb	.Lclear_tail
	vmovdqu	%ymm0, (%r9)
	addq	$32, %r9
	subq	$4, %r8
	jmp	.Lclear_vector

.Lclear_tail:
	testq	%r8, %r8
	je	.Lclear_done
	movq	$0, (%r9)
	addq	$8, %r9
	decq	%r8
	jne	.Lclear_tail

.Lclear_done:
	vzeroupper

	# RDI = n (nonzero), RSI = current data pointer, RCX = hist base.
.Laccumulate:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %rsi
	decq	%rdi
	jne	.Laccumulate

	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
