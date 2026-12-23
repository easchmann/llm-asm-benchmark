	.text
	.globl gemver
	.type gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	movq	40(%rsp), %r10		# w
	movq	48(%rsp), %r11		# x
	movq	56(%rsp), %r12		# y
	movq	64(%rsp), %r13		# z

	# Step 1: A += u1 v1^T + u2 v2^T
	movq	%rsi, %r14
	xorl	%ebx, %ebx
1:
	movsd	(%rdx,%rbx,8), %xmm2
	movsd	(%r8,%rbx,8), %xmm3
	xorl	%eax, %eax
2:
	movsd	(%rcx,%rax,8), %xmm4
	mulsd	%xmm2, %xmm4
	movsd	(%r9,%rax,8), %xmm5
	mulsd	%xmm3, %xmm5
	movsd	(%r14,%rax,8), %xmm6
	addsd	%xmm4, %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, (%r14,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jne	2b
	leaq	(%r14,%rdi,8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jne	1b

	# Step 2: x += beta * A^T y
	movq	%rsi, %r14
	xorl	%ebx, %ebx
3:
	movsd	(%r12,%rbx,8), %xmm2
	mulsd	%xmm1, %xmm2
	xorl	%eax, %eax
4:
	movsd	(%r14,%rax,8), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	(%r11,%rax,8), %xmm4
	movsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jne	4b
	leaq	(%r14,%rdi,8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jne	3b

	# x += z
	xorl	%eax, %eax
5:
	movsd	(%r11,%rax,8), %xmm4
	addsd	(%r13,%rax,8), %xmm4
	movsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jne	5b

	# Step 3: w += alpha * A x
	movq	%rsi, %r14
	xorl	%ebx, %ebx
6:
	xorpd	%xmm4, %xmm4
	xorl	%eax, %eax
7:
	movsd	(%r14,%rax,8), %xmm5
	mulsd	(%r11,%rax,8), %xmm5
	addsd	%xmm5, %xmm4
	incq	%rax
	cmpq	%rdi, %rax
	jne	7b
	mulsd	%xmm0, %xmm4
	addsd	(%r10,%rbx,8), %xmm4
	movsd	%xmm4, (%r10,%rbx,8)
	leaq	(%r14,%rdi,8), %r14
	incq	%rbx
	cmpq	%rdi, %rbx
	jne	6b

	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
