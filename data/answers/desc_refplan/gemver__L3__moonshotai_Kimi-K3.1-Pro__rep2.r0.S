	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# Preserve the callee-saved registers used below.
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Stack arguments: w, x, y, z.
	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	# r15 is the largest multiple of four not exceeding n.
	movq	%rdi, %r15
	andq	$-4, %r15

	#
	# 1. A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	#
	movq	%rsi, %r13		# Current row of A
	xorl	%r14d, %r14d		# i = 0
.L_A_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]
	xorl	%eax, %eax		# j = 0

.L_A_vector_test:
	cmpq	%r15, %rax
	jae	.L_A_tail_test

	vmovupd	(%rcx,%rax,8), %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmovupd	(%r13,%rax,8), %ymm6
	vmulpd	%ymm2, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.L_A_vector_test

.L_A_tail_test:
	cmpq	%rdi, %rax
	jae	.L_A_row_done

	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rax,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)

	incq	%rax
	jmp	.L_A_tail_test

.L_A_row_done:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L_A_row

	#
	# 2. x[c] += beta * A[r][c] * y[r], accumulating by rows of A.
	#    This computes x += beta * A^T * y.
	#
	movq	%rsi, %r13		# Current row of A
	xorl	%r14d, %r14d		# r = 0
.L_x_row:
	vmulsd	(%rbx,%r14,8), %xmm1, %xmm2
	vbroadcastsd	%xmm2, %ymm2	# beta * y[r]
	xorl	%eax, %eax		# c = 0

.L_x_vector_test:
	cmpq	%r15, %rax
	jae	.L_x_tail_test

	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.L_x_vector_test

.L_x_tail_test:
	cmpq	%rdi, %rax
	jae	.L_x_row_done

	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	(%r13,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)

	incq	%rax
	jmp	.L_x_tail_test

.L_x_row_done:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L_x_row

	#
	# 3. x += z
	#
	xorl	%eax, %eax
.L_xz_vector_test:
	cmpq	%r15, %rax
	jae	.L_xz_tail_test

	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.L_xz_vector_test

.L_xz_tail_test:
	cmpq	%rdi, %rax
	jae	.L_xz_done

	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)

	incq	%rax
	jmp	.L_xz_tail_test

.L_xz_done:
	#
	# 4. w[i] += alpha * dot(A[i][:], x)
	#
	movq	%rsi, %r13		# Current row of A
	xorl	%r14d, %r14d		# i = 0
.L_w_row:
	vxorpd	%ymm2, %ymm2, %ymm2	# Four-lane dot-product accumulator
	xorl	%eax, %eax		# j = 0

.L_w_vector_test:
	cmpq	%r15, %rax
	jae	.L_w_reduce

	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%r11,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.L_w_vector_test

.L_w_reduce:
	# Reduce the four vector lanes to the low scalar of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.L_w_tail_test:
	cmpq	%rdi, %rax
	jae	.L_w_finish

	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r11,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	incq	%rax
	jmp	.L_w_tail_test

.L_w_finish:
	vmulsd	%xmm2, %xmm0, %xmm2	# alpha * dot product
	vmovsd	(%r10,%r14,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L_w_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
