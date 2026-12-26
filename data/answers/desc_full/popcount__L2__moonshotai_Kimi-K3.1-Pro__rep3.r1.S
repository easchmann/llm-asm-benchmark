	.text
	.p2align 4
	.globl popcount
	.type popcount, @function
popcount:
	movq	%rdi, %rcx

	/* Constants for the scalar SWAR population count. */
	movabsq	$0x5555555555555555, %r9
	movabsq	$0x3333333333333333, %r10
	movabsq	$0x0f0f0f0f0f0f0f0f, %r11
	movabsq	$0x0101010101010101, %rdi

	.p2align 4
.Lloop:
	movq	(%rsi), %rax

	/* x = x - ((x >> 1) & 0x5555555555555555). */
	movq	%rax, %r8
	shrq	$1, %r8
	andq	%r9, %r8
	subq	%r8, %rax

	/* Sum the bit counts within each two-bit field. */
	movq	%rax, %r8
	shrq	$2, %r8
	andq	%r10, %rax
	andq	%r10, %r8
	addq	%r8, %rax

	/* Sum adjacent four-bit fields, leaving a count in each byte. */
	movq	%rax, %r8
	shrq	$4, %r8
	addq	%r8, %rax
	andq	%r11, %rax

	/* The multiplication gathers the byte counts into the top byte. */
	imulq	%rdi, %rax
	shrq	$56, %rax
	movq	%rax, (%rdx)

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jne	.Lloop

	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
