	.text
	.globl	popcount
	.type	popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone

	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11
	movabsq	$0x0101010101010101, %r8

	.p2align 4
.Lloop:
	decq	%rdi
	movq	(%rsi,%rdi,8), %rcx

	movq	%rcx, %rax
	shrq	$1, %rax
	andq	%r9, %rax
	subq	%rax, %rcx

	movq	%rcx, %rax
	andq	%r10, %rax
	shrq	$2, %rcx
	andq	%r10, %rcx
	addq	%rcx, %rax

	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rcx, %rax
	andq	%r11, %rax

	imulq	%r8, %rax
	shrq	$56, %rax

	movq	%rax, (%rdx,%rdi,8)

	testq	%rdi, %rdi
	jne	.Lloop

.Ldone:
	ret
	.size	popcount, .-popcount
