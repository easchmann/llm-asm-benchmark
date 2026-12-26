	.text
	.globl	scal
	.type	scal, @function
scal:
	# n is in %rdi, a is in %xmm0, and x is in %rsi.
.Lloop:
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdi
	jne	.Lloop
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
