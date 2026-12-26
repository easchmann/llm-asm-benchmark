	.text
	.globl	popcount
	.type	popcount, @function
popcount:
.Louter:
	movq	(%rsi), %rcx		# v = a[i]
	xorl	%eax, %eax		# c = 0
	testq	%rcx, %rcx
	je	.Lstore

.Linner:
	leaq	-1(%rcx), %r8
	andq	%r8, %rcx		# v &= v - 1
	incq	%rax			# c++
	testq	%rcx, %rcx
	jne	.Linner

.Lstore:
	movq	%rax, (%rdx)		# counts[i] = c
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Louter
	ret
	.size	popcount, .-popcount

	.section	.note.GNU-stack,"",@progbits
