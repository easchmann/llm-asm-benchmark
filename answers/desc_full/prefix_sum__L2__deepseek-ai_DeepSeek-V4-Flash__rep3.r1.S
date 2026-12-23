	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	// rdi = n, rsi = a, rdx = out
	testq	%rdi, %rdi
	jle	.Ldone

	// out[0] = a[0]
	movq	(%rsi), %rax
	movq	%rax, (%rdx)

	decq	%rdi
	jz	.Ldone

	// rcx = remaining count (n-1)
	movq	%rdi, %rcx

	// Set up pointers for the loop: rsi -> a[1], rdx -> out[1]
	addq	$8, %rsi
	addq	$8, %rdx

	// rax already holds running sum = a[0]
	// Scalar loop processes one element at a time
.Lloop:
	movq	(%rsi), %r8
	addq	%r8, %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
