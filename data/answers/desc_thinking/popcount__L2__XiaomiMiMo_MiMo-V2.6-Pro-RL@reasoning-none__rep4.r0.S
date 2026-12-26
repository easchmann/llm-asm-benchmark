	.text
	.globl popcount
	.type popcount, @function
popcount:
	pushq	%rbx

	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0F0F0F0F0F0F0F0F, %r10
	movabsq	$0x0101010101010101, %r11

	xorq	%rax, %rax
	testq	%rdi, %rdi
	jle	.Ldone

.Lloop:
	movq	(%rsi,%rax,8), %rcx

	movq	%rcx, %rbx
	shrq	$1, %rbx
	andq	%r8, %rbx
	subq	%rbx, %rcx

	movq	%rcx, %rbx
	shrq	$2, %rbx
	andq	%r9, %rbx
	andq	%r9, %rcx
	addq	%rbx, %rcx

	movq	%rcx, %rbx
	shrq	$4, %rbx
	addq	%rbx, %rcx
	andq	%r10, %rcx

	imulq	%r11, %rcx
	shrq	$56, %rcx

	movq	%rcx, (%rdx,%rax,8)

	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lloop

.Ldone:
	popq	%rbx
	ret

	.size popcount, .-popcount
