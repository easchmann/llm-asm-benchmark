	.text
	.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %r10		# n
	movq	%rsi, %r11		# x1
	movq	%rdx, %r12		# x2
	movq	%rcx, %r13		# y_1
	movq	%r8, %r14		# y_2
	movq	%r9, %r15		# A

	# Check if n == 0 return (although n >= 1 guaranteed)
	testq	%r10, %r10
	jz	.Ldone

	xorq	%rbx, %rbx		# i = 0

.Lrow_loop:
	# x1[i] = x1[i] + sum_{j} A[i*n + j] * y1[j]
	movq	%rbx, %rax
	imulq	%r10, %rax		# rax = i*n
	leaq	(%r15,%rax,8), %rcx	# row_ptr = A + i*n
	movsd	(%r11,%rbx,8), %xmm0	# sum = x1[i]
	xorq	%rdx, %rdx		# j = 0
.Lrow_inner:
	movsd	(%rcx,%rdx,8), %xmm1	# A[i*n + j]
	mulsd	(%r13,%rdx,8), %xmm1	# * y1[j]
	addsd	%xmm1, %xmm0
	incq	%rdx
	cmpq	%r10, %rdx
	jl	.Lrow_inner
	movsd	%xmm0, (%r11,%rbx,8)	# store x1[i]
	incq	%rbx
	cmpq	%r10, %rbx
	jl	.Lrow_loop

	# Now column-wise: x2[i] += sum_{j} A[j*n + i] * y2[j]
	xorq	%rbx, %rbx		# i = 0
.Lcol_loop:
	movsd	(%r12,%rbx,8), %xmm0	# sum = x2[i]
	xorq	%rdx, %rdx		# j = 0
.Lcol_inner:
	movq	%rdx, %rax
	imulq	%r10, %rax		# j*n
	addq	%rbx, %rax		# j*n + i
	movsd	(%r15,%rax,8), %xmm1	# A[j*n + i]
	mulsd	(%r14,%rdx,8), %xmm1	# * y2[j]
	addsd	%xmm1, %xmm0
	incq	%rdx
	cmpq	%r10, %rdx
	jl	.Lcol_inner
	movsd	%xmm0, (%r12,%rbx,8)	# store x2[i]
	incq	%rbx
	cmpq	%r10, %rbx
	jl	.Lcol_loop

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
