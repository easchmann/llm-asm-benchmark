# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V ABI:
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   stack on entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
#
# Register use after prologue:
#   r10 = w, r11 = x, rbx = y, r12 = z
#   r13 = pointer to current row of A, r14 = row index i
#   rax = column index j, r15 = n & -4 (number of vectorized columns)
#   xmm0 = alpha, xmm1 = beta, ymm7 = broadcast beta, ymm2-ymm6 = temporaries

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15			# 40 bytes pushed, stack args at 48..72(%rsp)

	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n rounded down to a multiple of 4

	vbroadcastsd	%xmm1, %ymm7	# ymm7 = {beta, beta, beta, beta}

	# --------------------------------------------------------
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# --------------------------------------------------------
	movq	%rsi, %r13		# r13 = &A[0][0]
	xorq	%r14, %r14		# i = 0
.L1_row:
	cmpq	%rdi, %r14
	jge	.L1_done
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i] in all lanes
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i] in all lanes
	xorq	%rax, %rax		# j = 0
.L1_vec:
	cmpq	%r15, %rax
	jge	.L1_scalar
	vmovupd	(%r13,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm5	# v1[j..j+3]
	vmovupd	(%r9,%rax,8), %ymm6	# v2[j..j+3]
	vmulpd	%ymm2, %ymm5, %ymm5	# u1[i]*v1[j..j+3]
	vmulpd	%ymm3, %ymm6, %ymm6	# u2[i]*v2[j..j+3]
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_scalar:
	cmpq	%rdi, %rax
	jge	.L1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm2, %xmm5, %xmm5	# low lanes of ymm2/ymm3 hold u1[i]/u2[i]
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_scalar
.L1_next:
	leaq	(%r13,%rdi,8), %r13	# advance one A row (8*n bytes)
	incq	%r14
	jmp	.L1_row
.L1_done:

	# --------------------------------------------------------
	# Step 2: x[j] += beta * y[i] * A[i][j]  (i.e. x += beta*A^T*y)
	# --------------------------------------------------------
	movq	%rsi, %r13		# back to &A[0][0] (A is now updated)
	xorq	%r14, %r14		# i = 0
.L2_row:
	cmpq	%rdi, %r14
	jge	.L2_done
	vbroadcastsd	(%rbx,%r14,8), %ymm4	# y[i] in all lanes
	vmulpd	%ymm7, %ymm4, %ymm4	# t = beta*y[i] in all lanes
	xorq	%rax, %rax		# j = 0
.L2_vec:
	cmpq	%r15, %rax
	jge	.L2_scalar
	vmovupd	(%r13,%rax,8), %ymm5	# A[i][j..j+3]
	vmovupd	(%r11,%rax,8), %ymm6	# x[j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_scalar:
	cmpq	%rdi, %rax
	jge	.L2_next
	vmovsd	(%r13,%rax,8), %xmm5
	vmovsd	(%r11,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm5, %xmm5	# low lane of ymm4 holds beta*y[i]
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_scalar
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L2_row
.L2_done:

	# --------------------------------------------------------
	# Step 3: x[j] += z[j]
	# --------------------------------------------------------
	xorq	%rax, %rax		# j = 0
.L3_vec:
	cmpq	%r15, %rax
	jge	.L3_scalar
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_scalar:
	cmpq	%rdi, %rax
	jge	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_scalar
.L3_done:

	# --------------------------------------------------------
	# Step 4: w[i] += alpha * (A[i][:] . x[:])
	# --------------------------------------------------------
	movq	%rsi, %r13		# back to &A[0][0]
	xorq	%r14, %r14		# i = 0
.L4_row:
	cmpq	%rdi, %r14
	jge	.L4_done
	vxorpd	%ymm2, %ymm2, %ymm2	# 4-lane dot product accumulator
	xorq	%rax, %rax		# j = 0
.L4_vec:
	cmpq	%r15, %rax
	jge	.L4_reduce
	vmovupd	(%r13,%rax,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%r11,%rax,8), %ymm5	# x[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.L4_vec
.L4_reduce:
	# horizontal sum of ymm2 into the low lane of xmm2.
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2	# lanes 0+2, 1+3
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# vector part of the dot product
.L4_scalar:
	cmpq	%rdi, %rax
	jge	.L4_store
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%r11,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	incq	%rax
	jmp	.L4_scalar
.L4_store:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot
	vaddsd	(%r10,%r14,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L4_row
.L4_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
