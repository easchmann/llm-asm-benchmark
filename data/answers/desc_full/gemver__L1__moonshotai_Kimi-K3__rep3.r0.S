	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments on entry:
	#   rdi = n, xmm0 = alpha, xmm1 = beta
	#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
	#   stack: 48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z
	#   (offsets after the 5 pushes above)

	movq	48(%rsp), %r15		# r15 = w
	movq	56(%rsp), %r12		# r12 = x
	movq	64(%rsp), %r13		# r13 = y
	movq	72(%rsp), %r14		# r14 = z

	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n rounded down to multiple of 4

	vbroadcastsd %xmm0, %ymm5	# ymm5/xmm5 = alpha in every lane
	vbroadcastsd %xmm1, %ymm4	# ymm4/xmm4 = beta in every lane

	# ---------------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------
	xorl	%r10d, %r10d		# i = 0
.Lp1_outer:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11	# r11 = &A[i*n]
	vbroadcastsd (%rdx,%r10,8), %ymm2	# u1[i]
	vbroadcastsd (%r8,%r10,8), %ymm3	# u2[i]
	xorl	%eax, %eax		# j = 0
.Lp1_vec:
	cmpq	%rbx, %rax
	jge	.Lp1_scal_check
	vmovupd	(%r11,%rax,8), %ymm0	# A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm1	# v1[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1	# u1[i]*v1[j]
	vaddpd	%ymm1, %ymm0, %ymm0	# A + u1*v1
	vmovupd	(%r9,%rax,8), %ymm1	# v2[j..j+3]
	vmulpd	%ymm3, %ymm1, %ymm1	# u2[i]*v2[j]
	vaddpd	%ymm1, %ymm0, %ymm0	# ... + u2*v2
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_scal_check:
	cmpq	%rdi, %rax
	jge	.Lp1_next
.Lp1_scal:
	vmovsd	(%r11,%rax,8), %xmm0
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp1_scal
.Lp1_next:
	incq	%r10
	jmp	.Lp1_outer
.Lp1_done:

	# ---------------------------------------------------------------
	# Phase 2: x[i] += beta * A[j][i] * y[j]  (row j of A at a time,
	# accumulating into x; per-element j-order accumulation preserved)
	# ---------------------------------------------------------------
	xorl	%r10d, %r10d		# j = 0
.Lp2_outer:
	cmpq	%rdi, %r10
	jge	.Lp2_done
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11	# r11 = &A[j*n]
	vbroadcastsd (%r13,%r10,8), %ymm3	# y[j]
	xorl	%eax, %eax		# i = 0
.Lp2_vec:
	cmpq	%rbx, %rax
	jge	.Lp2_scal_check
	vmovupd	(%r11,%rax,8), %ymm1	# A[j][i..i+3]
	vmulpd	%ymm4, %ymm1, %ymm1	# beta * A
	vmulpd	%ymm3, %ymm1, %ymm1	# (beta*A) * y[j]
	vaddpd	(%r12,%rax,8), %ymm1, %ymm1	# += x[i..i+3]
	vmovupd	%ymm1, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_scal_check:
	cmpq	%rdi, %rax
	jge	.Lp2_next
.Lp2_scal:
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r12,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp2_scal
.Lp2_next:
	incq	%r10
	jmp	.Lp2_outer
.Lp2_done:

	# ---------------------------------------------------------------
	# Phase 3: x[i] += z[i]
	# ---------------------------------------------------------------
	xorl	%eax, %eax		# i = 0
.Lp3_vec:
	cmpq	%rbx, %rax
	jge	.Lp3_scal_check
	vmovupd	(%r12,%rax,8), %ymm0
	vaddpd	(%r14,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lp3_vec
.Lp3_scal_check:
	cmpq	%rdi, %rax
	jge	.Lp4_start
.Lp3_scal:
	vmovsd	(%r12,%rax,8), %xmm0
	vaddsd	(%r14,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp3_scal

	# ---------------------------------------------------------------
	# Phase 4: w[i] += alpha * (sum over j of A[i][j] * x[j])
	# (accumulated per term as alpha*A[i][j]*x[j], j in order)
	# ---------------------------------------------------------------
.Lp4_start:
	xorl	%r10d, %r10d		# i = 0
.Lp4_outer:
	cmpq	%rdi, %r10
	jge	.Ldone
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rsi,%rax,8), %r11	# r11 = &A[i*n]
	vmovsd	(%r15,%r10,8), %xmm0	# acc = w[i]
	xorl	%eax, %eax		# j = 0
.Lp4_scal:
	vmovsd	(%r11,%rax,8), %xmm1	# A[i][j]
	vmulsd	%xmm5, %xmm1, %xmm1	# alpha * A[i][j]
	vmulsd	(%r12,%rax,8), %xmm1, %xmm1	# * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lp4_scal
	vmovsd	%xmm0, (%r15,%r10,8)	# w[i] = acc
	incq	%r10
	jmp	.Lp4_outer

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
