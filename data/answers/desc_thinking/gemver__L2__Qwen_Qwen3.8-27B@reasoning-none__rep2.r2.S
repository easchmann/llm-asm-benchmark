	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = alpha (passed in xmm0)
#   rdx = beta  (passed in xmm1)
#   rcx = A
#   r8  = u1
#   r9  = v1
#   stack[0] = u2
#   stack[1] = v2
#   stack[2] = w
#   stack[3] = x
#   stack[4] = y
#   stack[5] = z

gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r10
	push	%r11
	sub	$16, %rsp

	# Assign registers
	mov	%rdi, %r12       # r12 = n
	mov	%rcx, %r13       # r13 = A
	mov	%r8, %r14        # r14 = u1
	mov	%r9, %r15        # r15 = v1
	mov	24(%rbp), %r10   # r10 = u2
	mov	32(%rbp), %r11   # r11 = v2
	mov	40(%rbp), %rbx   # rbx = w
	mov	48(%rbp), %rsi   # rsi = x
	mov	56(%rbp), %rdx   # rdx = y
	mov	64(%rbp), %rcx   # rcx = z

	# xmm0 = alpha, xmm1 = beta (already in these from calling convention)

	# STEP 1: A = A + u1*v1^T + u2*v2^T
	# For each row i (0-indexed), add u1[i]*v1[j] + u2[i]*v2[j] to A[i*n+j]
	mov	%r12, %rax
	dec	%rax
.Ls1_i:
	test	%rax, %rax
	jl	.Ls1_end
	# i = rax
	mov	%rax, %r8
	shl	$3, %r8
	movsd	(%r14,%r8), %xmm2   # xmm2 = u1[i]
	mov	%rax, %r8
	shl	$3, %r8
	movsd	(%r10,%r8), %xmm3   # xmm3 = u2[i]
	mov	%rax, %r8
	imul	%r12, %r8
	shl	$3, %r8
	lea	(%r13,%r8), %r8       # r8 = pointer to row i of A
	mov	%r12, %rdx
	dec	%rdx
.Ls1_j:
	test	%rdx, %rdx
	jl	.Ls1_jend
	# j = rdx
	mov	%rdx, %r9
	shl	$3, %r9
	movsd	(%r15,%r9), %xmm4   # xmm4 = v1[j]
	mov	%rdx, %r9
	shl	$3, %r9
	movsd	(%r11,%r9), %xmm5   # xmm5 = v2[j]
	mulsd	%xmm2, %xmm4        # xmm4 = u1[i]*v1[j]
	mulsd	%xmm3, %xmm5        # xmm5 = u2[i]*v2[j]
	addsd	%xmm5, %xmm4        # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
	mov	%rdx, %r9
	shl	$3, %r9
	addsd	(%r8,%r9), %xmm4    # xmm4 += A[i*n+j]
	movsd	%xmm4, (%r8,%r9)   # A[i*n+j] = xmm4
	dec	%rdx
	jmp	.Ls1_j
.Ls1_jend:
	dec	%rax
	jmp	.Ls1_i
.Ls1_end:

	# STEP 2: x = x + beta*A^T*y + z
	# For each i (0-indexed), x[i] = x[i] + beta * sum_j A[j*n+i] * y[j] + z[i]
	mov	%r12, %rax
	dec	%rax
.Ls2_i:
	test	%rax, %rax
	jl	.Ls2_end
	# i = rax
	pxor	%xmm4, %xmm4
	mov	%r12, %rdx
	dec	%rdx
.Ls2_j:
	test	%rdx, %rdx
	jl	.Ls2_jend
	# j = rdx
	mov	%rdx, %r8
	imul	%r12, %r8
	add	%rax, %r8
	shl	$3, %r8
	mov	%rdx, %r9
	shl	$3, %r9
	movsd	(%r13,%r8), %xmm5   # xmm5 = A[j*n+i]
	mulsd	(%rdx,%r9), %xmm5   # xmm5 *= y[j]
	addsd	%xmm5, %xmm4        # xmm4 += A[j*n+i]*y[j]
	dec	%rdx
	jmp	.Ls2_j
.Ls2_jend:
	mov	%rax, %r8
	shl	$3, %r8
	mulsd	%xmm1, %xmm4        # xmm4 *= beta
	movsd	(%rcx,%r8), %xmm5   # xmm5 = z[i]
	addsd	%xmm5, %xmm4        # xmm4 += z[i]
	movsd	(%rsi,%r8), %xmm5   # xmm5 = x[i]
	addsd	%xmm5, %xmm4        # xmm4 += x[i]
	movsd	%xmm4, (%rsi,%r8)   # x[i] = xmm4
	dec	%rax
	jmp	.Ls2_i
.Ls2_end:

	# STEP 3: w = w + alpha*A*x
	# For each i (0-indexed), w[i] = w[i] + alpha * sum_j A[i*n+j] * x[j]
	mov	%r12, %rax
	dec	%rax
.Ls3_i:
	test	%rax, %rax
	jl	.Ls3_end
	# i = rax
	mov	%rax, %r8
	imul	%r12, %r8
	shl	$3, %r8
	lea	(%r13,%r8), %r8       # r8 = pointer to row i of A
	pxor	%xmm4, %xmm4
	mov	%r12, %rdx
	dec	%rdx
.Ls3_j:
	test	%rdx, %rdx
	jl	.Ls3_jend
	# j = rdx
	mov	%rdx, %r9
	shl	$3, %r9
	movsd	(%r8,%r9), %xmm5    # xmm5 = A[i*n+j]
	mulsd	(%rsi,%r9), %xmm5   # xmm5 *= x[j]
	addsd	%xmm5, %xmm4        # xmm4 += A[i*n+j]*x[j]
	dec	%rdx
	jmp	.Ls3_j
.Ls3_jend:
	mov	%rax, %r8
	shl	$3, %r8
	mulsd	%xmm0, %xmm4        # xmm4 *= alpha
	movsd	(%rbx,%r8), %xmm5   # xmm5 = w[i]
	addsd	%xmm5, %xmm4        # xmm4 += w[i]
	movsd	%xmm4, (%rbx,%r8)   # w[i] = xmm4
	dec	%rax
	jmp	.Ls3_i
.Ls3_end:

	add	$16, %rsp
	pop	%r11
	pop	%r10
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
