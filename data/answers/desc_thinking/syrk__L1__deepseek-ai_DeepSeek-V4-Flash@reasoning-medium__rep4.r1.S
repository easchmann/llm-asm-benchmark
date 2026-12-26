	.text
	.globl syrk
	.type syrk, @function
syrk:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp			# space for alpha and beta

	# Save alpha and beta
	movsd	%xmm0, 0(%rsp)			# alpha
	movsd	%xmm1, 8(%rsp)			# beta

	# Move arguments to callee-saved registers
	movq	%rdi, %r12			# n
	movq	%rsi, %r13			# m
	movq	%r8,  %r14			# C
	movq	%r9,  %r15			# A

	# i = 0
	xorl	%ebx, %ebx

outer_loop:
	cmpq	%r12, %rbx			# i < n ?
	jge	done

	# C_row = C + i * n * 8
	movq	%rbx, %rax
	imulq	%r12, %rax
	leaq	(%r14,%rax,8), %r10		# r10 = &C[i][0]

	# A_i = A + i * m * 8
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %r8		# r8 = &A[i][0]

	# j = 0
	xorl	%ebp, %ebp

inner_loop:
	cmpq	%rbx, %rbp			# j <= i ?
	jg	next_i

	# A_j = A + j * m * 8
	movq	%rbp, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %rcx		# rcx = &A[j][0]

	# C_ij = C_row + j * 8
	leaq	(%r10,%rbp,8), %r9		# r9 = &C[i][j]

	# sum = 0
	xorpd	%xmm0, %xmm0

	# k = 0
	xorl	%r11d, %r11d

sum_loop:
	cmpq	%r13, %r11
	jge	finish_sum

	movsd	(%r8,%r11,8), %xmm1		# A[i][k]
	mulsd	(%rcx,%r11,8), %xmm1		# * A[j][k]
	addsd	%xmm1, %xmm0
	incq	%r11
	jmp	sum_loop

finish_sum:
	# result = beta * C[i][j] + alpha * sum
	movsd	8(%rsp), %xmm2			# beta
	mulsd	(%r9), %xmm2			# beta * C[i][j]

	movsd	0(%rsp), %xmm3			# alpha
	mulsd	%xmm0, %xmm3			# alpha * sum

	addsd	%xmm3, %xmm2
	movsd	%xmm2, (%r9)			# store to C[i][j]

	incq	%rbp
	jmp	inner_loop

next_i:
	incq	%rbx
	jmp	outer_loop

done:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
