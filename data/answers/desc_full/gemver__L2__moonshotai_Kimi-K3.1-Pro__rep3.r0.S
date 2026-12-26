	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	# Integer/pointer arguments on entry:
	#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   xmm0 = alpha, xmm1 = beta
	# Stack arguments: w, x, y, z.

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %r12		# y
	movq	72(%rsp), %r13		# z

	movq	%rdi, %r15
	salq	$3, %r15		# r15 = row stride in bytes (8*n)

	# A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
	movq	%rsi, %rbx		# current row of A
	xorl	%r14d, %r14d		# i = 0
.Lupdate_A_row:
	movsd	(%rdx,%r14,8), %xmm2	# u1[i]
	movsd	(%r8,%r14,8), %xmm3	# u2[i]
	xorl	%eax, %eax		# j = 0
.Lupdate_A_col:
	movsd	(%rbx,%rax,8), %xmm4

	movsd	(%rcx,%rax,8), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4

	movsd	(%r9,%rax,8), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4

	movsd	%xmm4, (%rbx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lupdate_A_col

	addq	%r15, %rbx
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lupdate_A_row

	# x[i] = x[i] + beta * sum_j(A[j,i] * y[j]) + z[i]
	xorl	%ebx, %ebx		# i = column index
.Lcompute_x_column:
	pxor	%xmm2, %xmm2		# dot product = 0
	movq	%rsi, %rax		# current row of A
	xorl	%r14d, %r14d		# j = 0
.Lcompute_x_dot:
	movsd	(%rax,%rbx,8), %xmm3
	mulsd	(%r12,%r14,8), %xmm3
	addsd	%xmm3, %xmm2

	addq	%r15, %rax
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lcompute_x_dot

	mulsd	%xmm1, %xmm2		# beta * dot product
	addsd	(%r11,%rbx,8), %xmm2	# + x[i]
	addsd	(%r13,%rbx,8), %xmm2	# + z[i]
	movsd	%xmm2, (%r11,%rbx,8)

	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lcompute_x_column

	# w[i] = w[i] + alpha * sum_j(A[i,j] * x[j])
	movq	%rsi, %rax		# current row of A
	xorl	%ebx, %ebx		# i = 0
.Lcompute_w_row:
	pxor	%xmm2, %xmm2		# dot product = 0
	xorl	%r14d, %r14d		# j = 0
.Lcompute_w_dot:
	movsd	(%rax,%r14,8), %xmm3
	mulsd	(%r11,%r14,8), %xmm3
	addsd	%xmm3, %xmm2

	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lcompute_w_dot

	mulsd	%xmm0, %xmm2		# alpha * dot product
	addsd	(%r10,%rbx,8), %xmm2	# + w[i]
	movsd	%xmm2, (%r10,%rbx,8)

	addq	%r15, %rax
	incq	%rbx
	cmpq	%rdi, %rbx
	jb	.Lcompute_w_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
