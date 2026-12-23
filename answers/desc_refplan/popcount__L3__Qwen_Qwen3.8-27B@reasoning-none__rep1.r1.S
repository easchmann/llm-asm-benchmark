	.text
	.globl popcount
	.type popcount, @function

popcount:
	# n is in rdi, a is in rsi, counts is in rdx
	movabs	$0x5555555555555555, %r8
	movabs	$0x3333333333333333, %r9
	movabs	$0x0f0f0f0f0f0f0f0f, %r10
	movabs	$0x0101010101010101, %r11

.Lloop:
	cmpq	$0, %rdi
	je	.Ldone
	movq	(%rsi), %rax
	movq	%rax, %rcx
	shrq	$1, %rcx
	andq	%r8, %rcx
	subq	%rcx, %rax
	movq	%rax, %rcx
	andq	%r9, %rcx
	movq	%rax, %r12
	shrq	$2, %r12
	andq	%r9, %r12
	addq	%r12, %rcx
	movq	%rcx, %rax
	movq	%rax, %rcx
	shrq	$4, %rcx
	addq	%rax, %rcx
	andq	%r10, %rcx
	movq	%rcx, %rax
	mulq	%r11
	shrq	$56, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jmp	.Lloop

.Ldone:
	ret
