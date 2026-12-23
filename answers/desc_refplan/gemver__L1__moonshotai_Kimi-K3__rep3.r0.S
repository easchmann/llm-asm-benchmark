	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# System V: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1,
	#           rcx=v1, r8=u2, r9=v2
	# on entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		# r10 = w
	movq	56(%rsp), %r11		# r11 = x
	movq	64(%rsp), %rbx		# rbx = y
	movq	72(%rsp), %r12		# r12 = z

	movq	%rdi, %r15
	andq	$-4, %r15		# r15 = n & -4 (vector limit)

	vmovddup %xmm1, %xmm2
	vinsertf128 $1, %xmm2, %ymm2, %ymm2	# ymm2 = beta broadcast

	# ---- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----
	xorq	%r14, %r14		# i = 0
	movq	%rsi, %r13		# r13 = &A[i][0]
.L1_outer:
	cmpq	%rdi, %r14
	jge	.L1_done
	vbroadcastsd (%rdx,%r14,8), %ymm3	# ymm3 = u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm4	# ymm4 = u2[i]
	xorq	%rax, %rax		# j = 0
.L1_vec:
	cmpq	%r15, %rax
	jge	.L1_tail
	vmovupd	(%r13,%rax,8), %ymm5	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm6	# v1[j..j+3]
	vmulpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	(%r9,%rax,8), %ymm7	# v2[j..j+3]
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.L1_vec
.L1_tail:
	cmpq	%rdi, %rax
	jge	.L1_rowdone
	vmovsd	(%r13,%rax,8), %xmm5
	vmovsd	(%rcx,%rax,8), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6	# xmm3 low lane = u1[i]
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	(%r9,%rax,8), %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7	# xmm4 low lane = u2[i]
	vaddsd	%xmm7, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.L1_tail
.L1_rowdone:
	leaq	(%r13,%rdi,8), %r13	# next row: r13 += 8*n
	incq	%r14
	jmp	.L1_outer
.L1_done:

	# ---- Step 2: x[c] += beta * (A^T y)[c], processed row by row ----
	xorq	%r14, %r14		# r = 0
	movq	%rsi, %r13
.L2_outer:
	cmpq	%rdi, %r14
	jge	.L2_done
	vbroadcastsd (%rbx,%r14,8), %ymm4	# y[r]
	vmulpd	%ymm2, %ymm4, %ymm4	# t = beta*y[r]
	xorq	%rax, %rax
.L2_vec:
	cmpq	%r15, %rax
	jge	.L2_tail
	vmovupd	(%r11,%rax,8), %ymm5	# x[c..c+3]
	vmovupd	(%r13,%rax,8), %ymm6	# A[r][c..c+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L2_vec
.L2_tail:
	cmpq	%rdi, %rax
	jge	.L2_rowdone
	vmovsd	(%r11,%rax,8), %xmm5
	vmovsd	(%r13,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	incq	%rax
	jmp	.L2_tail
.L2_rowdone:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L2_outer
.L2_done:

	# ---- Step 3: x[c] += z[c] ----
	xorq	%rax, %rax
.L3_vec:
	cmpq	%r15, %rax
	jge	.L3_tail
	vmovupd	(%r11,%rax,8), %ymm4
	vaddpd	(%r12,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.L3_vec
.L3_tail:
	cmpq	%rdi, %rax
	jge	.L3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	(%r12,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.L3_tail
.L3_done:

	# ---- Step 4: w[i] += alpha * dot(A row i, x) ----
	xorq	%r14, %r14		# i = 0
	movq	%rsi, %r13
.L4_outer:
	cmpq	%rdi, %r14
	jge	.L4_done
	vxorpd	%ymm4, %ymm4, %ymm4	# accumulator
	xorq	%rax, %rax
.L4_vec:
	cmpq	%r15, %rax
	jge	.L4_reduce
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	(%r11,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rax
	jmp	.L4_vec
.L4_reduce:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm4, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5	# xmm5 = partial dot product
.L4_tail:
	cmpq	%rdi, %rax
	jge	.L4_store
	vmovsd	(%r13,%rax,8), %xmm6
	vmulsd	(%r11,%rax,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	incq	%rax
	jmp	.L4_tail
.L4_store:
	vmulsd	%xmm0, %xmm5, %xmm5	# alpha * dot
	vmovsd	(%r10,%r14,8), %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5	# w[i] + alpha*dot
	vmovsd	%xmm5, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.L4_outer
.L4_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver
	.section .note.GNU-stack,"",@progbits
