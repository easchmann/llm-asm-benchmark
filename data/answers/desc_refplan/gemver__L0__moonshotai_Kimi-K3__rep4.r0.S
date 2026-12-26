	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# stack arguments (after 5 pushes: entry offsets + 40)
	movq	48(%rsp), %r10		# w
	movq	56(%rsp), %r11		# x
	movq	64(%rsp), %rbx		# y
	movq	72(%rsp), %r12		# z

	# rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	# xmm0 = alpha, xmm1 = beta
	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & -4 (vector loop bound)

	# -----------------------------------------------------------
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# -----------------------------------------------------------
	movq	%rsi, %r13		# r13 = &A[i][0]
	xorq	%r14, %r14		# i = 0
.L1_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r14,8), %ymm3	# u2[i]
	xorq	%rax, %rax		# j = 0
	cmpq	%r15, %rax
	jae	.L1_tail
.L1_vec:
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5	# u1[i]*v1[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm3, %ymm5	# u2[i]*v2[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jae	.L1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_next:
	leaq	(%r13,%rdi,8), %r13	# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L1_row

	# -----------------------------------------------------------
	# Step 2: x[c] += beta * A[r][c] * y[r]  (accumulate row by row)
	# -----------------------------------------------------------
	movq	%rsi, %r13		# r13 = &A[r][0]
	xorq	%r14, %r14		# r = 0
.L2_row:
	vmulsd	(%rbx,%r14,8), %xmm1, %xmm2	# t = beta * y[r]
	vbroadcastsd	%xmm2, %ymm2
	xorq	%rax, %rax		# c = 0
	cmpq	%r15, %rax
	jae	.L2_tail
.L2_vec:
	vmovupd	(%r11,%rax,8), %ymm3	# x[c..c+3]
	vmovupd	(%r13,%rax,8), %ymm4	# A[r][c..c+3]
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jae	.L2_next
	vmovsd	(%r11,%rax,8), %xmm3
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L2_row

	# -----------------------------------------------------------
	# Step 3: x[c] += z[c]
	# -----------------------------------------------------------
	xorq	%rax, %rax
	cmpq	%r15, %rax
	jae	.L3_tail
.L3_vec:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jae	.L4_init
	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r12,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail

	# -----------------------------------------------------------
	# Step 4: w[i] += alpha * (dot(A[i][:], x))
	# -----------------------------------------------------------
.L4_init:
	movq	%rsi, %r13		# r13 = &A[i][0]
	xorq	%r14, %r14		# i = 0
.L4_row:
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator
	xorq	%rax, %rax		# j = 0
	cmpq	%r15, %rax
	jae	.L4_reduce
.L4_vec:
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.L4_vec
.L4_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# xmm2 = partial dot product
.L4_tail:
	cmpq	%rdi, %rax
	jae	.L4_store
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vmulsd	%xmm2, %xmm0, %xmm3	# alpha * d
	vmovsd	(%r10,%r14,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13	# next row of A
	incq	%r14
	cmpq	%rdi, %r14
	jb	.L4_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
