	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	movslq	%edi, %rdi          # rdi = n (sign-extend)
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r8           # r8 = index i
	xorl	%eax, %eax
	.p2align 4
.Lloop:
	decq	%r8
	movq	(%rsi,%r8,8), %rdx  # rdx = a[i]

	# Swar popcount
	movq	%rdx, %rcx
	shrq	$1, %rcx
	andq	$0x5555555555555555, %rcx
	subq	%rcx, %rdx

	movq	%rdx, %rcx
	andq	$0x3333333333333333, %rdx
	shrq	$2, %rcx
	andq	$0x3333333333333333, %rcx
	addq	%rdx, %rcx

	movq	%rcx, %rdx
	shrq	$4, %rdx
	addq	%rdx, %rcx
	andq	$0x0f0f0f0f0f0f0f0f, %rcx

	imulq	$0x0101010101010101, %rcx, %rcx
	shrq	$56, %rcx

	movq	%rcx, (%rdx,%r8,8)

	testq	%r8, %r8
	jne	.Lloop

.Ldone:
	ret
	.size	popcount, .-popcount
