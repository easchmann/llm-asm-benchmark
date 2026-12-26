	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	testq	%rdi, %rdi
	jle	.Ldone
	unpcklpd %xmm0, %xmm0		# xmm0 = [a, a]
	movq	%rsi, %rdx		# current pointer
	movq	%rdi, %rax
	shrq	$1, %rax		# number of 2-element blocks
	je	.Ltail
.Lloop2:
	movupd	(%rdx), %xmm1
	mulpd	%xmm0, %xmm1
	movupd	%xmm1, (%rdx)
	addq	$16, %rdx
	subq	$1, %rax
	jne	.Lloop2
.Ltail:
	testq	$1, %rdi		# odd element left?
	je	.Ldone
	movsd	(%rdx), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rdx)
.Ldone:
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
