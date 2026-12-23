	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 argument locations:
#   n     = %rdi          alpha = %xmm0        beta = %xmm1
#   A     = %rsi          u1    = %rdx         v1   = %rcx
#   u2    = %r8           v2    = %r9
#   w     = 16(%rbp)      x     = 24(%rbp)
#   y     = 32(%rbp)      z     = 40(%rbp)   (after standard prologue)

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rsi, %rbx		# %rbx = A
	movq	16(%rbp), %r14		# %r14 = w
	movq	24(%rbp), %r12		# %r12 = x
	movq	32(%rbp), %r13		# %r13 = y
	movq	40(%rbp), %r15		# %r15 = z
	movq	%rdi, %rax
	andq	$-4, %rax		# n rounded down to multiple of 4
	movq	%rax, -48(%rbp)		# store n4  (loop bound for AVX)

# --------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# --------------------------------------------------------------------
	xorl	%r10d, %r10d		# i = 0
.Lp1_outer:
	cmpq	%rdi, %r10
	jge	.Lp1_done
	movq	%r10, %rax
	imulq	%rdi, %rax		# rax = i*n
	leaq	(%rbx,%rax,8), %r11	# %r11 = row pointer A[i]
	vbroadcastsd	(%rdx,%r10,8), %ymm2	# u1[i]
	vbroadcastsd	(%r8,%r10,8), %ymm3	# u2[i]
	xorl	%eax, %eax		# j = 0
.Lp1_vec:
	cmpq	-48(%rbp), %rax
	jge	.Lp1_scal
	vmovupd	(%rcx,%rax,8), %ymm4	# v1[j..j+3]
	vmulpd	%ymm2, %ymm4, %ymm4	# u1[i]*v1[j]
	vmovupd	(%r9,%rax,8), %ymm5	# v2[j..j+3]
	vmulpd	%ymm3, %ymm5, %ymm5	# u2[i]*v2[j]
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	(%r11,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_vec
.Lp1_scal:
	cmpq	%rdi, %rax
	jge	.Lp1_next
	vmovsd	(%rcx,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4	# u1[i]*v1[j]
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5	# u2[i]*v2[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	(%r11,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.Lp1_scal
.Lp1_next:
	incq	%r10
	jmp	.Lp1_outer
.Lp1_done:

# --------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
# (accumulate row-by-row: x[i] += (beta*y[j]) * A[j][i])
# --------------------------------------------------------------------
	vbroadcastsd	%xmm1, %ymm1	# beta in all lanes (low lane = beta)
	xorl	%r10d, %r10d		# j = 0
.Lp2_outer:
	cmpq	%rdi, %r10
	jge	.Lp2_done
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rbx,%rax,8), %r11	# row pointer A[j]
	vmovsd	(%r13,%r10,8), %xmm4	# y[j]
	vmulsd	%xmm1, %xmm4, %xmm4	# beta*y[j]
	vbroadcastsd	%xmm4, %ymm4
	xorl	%eax, %eax		# i = 0
.Lp2_vec:
	cmpq	-48(%rbp), %rax
	jge	.Lp2_scal
	vmovupd	(%r11,%rax,8), %ymm5	# A[j][i..i+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	(%r12,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%rax,8)	# x[i] += beta*y[j]*A[j][i]
	addq	$4, %rax
	jmp	.Lp2_vec
.Lp2_scal:
	cmpq	%rdi, %rax
	jge	.Lp2_next
	vmovsd	(%r11,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	(%r12,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%rax,8)
	incq	%rax
	jmp	.Lp2_scal
.Lp2_next:
	incq	%r10
	jmp	.Lp2_outer
.Lp2_done:

#	x[i] += z[i]
	xorl	%eax, %eax
.Lp2_z:
	cmpq	%rdi, %rax
	jge	.Lp3_begin
	vmovsd	(%r12,%rax,8), %xmm4
	vaddsd	(%r15,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rax,8)
	incq	%rax
	jmp	.Lp2_z

# --------------------------------------------------------------------
# Phase 3: w[i] += alpha * sum_j A[i][j] * x[j]
# --------------------------------------------------------------------
.Lp3_begin:
	vbroadcastsd	%xmm0, %ymm0	# alpha in all lanes (low lane = alpha)
	xorl	%r10d, %r10d		# i = 0
.Lp3_outer:
	cmpq	%rdi, %r10
	jge	.Ldone
	movq	%r10, %rax
	imulq	%rdi, %rax
	leaq	(%rbx,%rax,8), %r11	# row pointer A[i]
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator = 0
	xorl	%eax, %eax		# j = 0
.Lp3_vec:
	cmpq	-48(%rbp), %rax
	jge	.Lp3_hsum
	vmovupd	(%r11,%rax,8), %ymm3	# A[i][j..j+3]
	vmulpd	(%r12,%rax,8), %ymm3, %ymm3	# A[i][j]*x[j]
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lp3_vec
.Lp3_hsum:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# scalar dot product so far
.Lp3_scal:
	cmpq	%rdi, %rax
	jge	.Lp3_store
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%r12,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lp3_scal
.Lp3_store:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dot
	vaddsd	(%r14,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%r10,8)	# w[i] += ...
	incq	%r10
	jmp	.Lp3_outer

.Ldone:
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
