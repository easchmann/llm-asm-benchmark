	.text
	.globl mm2
	.type mm2, @function
mm2:
	# Function prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	# Save arguments
	movq	%rdi, -8(%rbp)	# ni
	movq	%rsi, -16(%rbp)	# nj
	movq	%rdx, -24(%rbp)	# nk
	movq	%rcx, -32(%rbp)	# nl
	movsd	%xmm0, -40(%rbp)	# alpha
	movsd	%xmm1, -48(%rbp)	# beta
	movq	%r8, -56(%rbp)	# tmp
	movq	%r9, -64(%rbp)	# A

	# Load remaining arguments from stack
	movq	16(%rbp), %rax
	movq	%rax, -72(%rbp)	# B
	movq	24(%rbp), %rax
	movq	%rax, -80(%rbp)	# C
	movq	32(%rbp), %rax
	movq	%rax, -88(%rbp)	# D

	# --- First loop: tmp[i*nj + j] = sum_k alpha * A[i*nk+k] * B[k*nj+j] ---
	movq	-8(%rbp), %rax
	testq	%rax, %rax
	jz	.done_first

	movq	-8(%rbp), %r15	# i counter
	xorl	%r15d, %r15d	# i = 0
.Lfirst_i:
	movq	-16(%rbp), %rax
	testq	%rax, %rax
	jz	.next_first_i

	xorl	%r14d, %r14d	# j = 0
.Lfirst_j:
	# tmp[i*nj + j] = 0.0
	movq	%r15, %rax
	imulq	-16(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-56(%rbp), %rcx
	addq	%rcx, %rax
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%rax)

	# inner k loop
	movq	-24(%rbp), %r13	# k counter
	xorl	%r13d, %r13d	# k = 0
.Lfirst_k:
	# load alpha, A[i*nk+k], B[k*nj+j]
	movsd	-40(%rbp), %xmm0	# alpha

	# A[i*nk+k]
	movq	%r15, %rax
	imulq	-24(%rbp), %rax
	addq	%r13, %rax
	shlq	$3, %rax
	movq	-64(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1	# A val

	mulsd	%xmm1, %xmm0	# alpha * A

	# B[k*nj+j]
	movq	%r13, %rax
	imulq	-16(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-72(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm1

	mulsd	%xmm1, %xmm0	# alpha * A * B

	# add to temporary sum
	movq	%r15, %rax
	imulq	-16(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-56(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%rax)

	incq	%r13
	cmpq	-24(%rbp), %r13
	jl	.Lfirst_k

	incq	%r14
	cmpq	-16(%rbp), %r14
	jl	.Lfirst_j

.Lnext_first_i:
	incq	%r15
	cmpq	-8(%rbp), %r15
	jl	.Lfirst_i

.done_first:

	# --- Second loop: D[i*nl+j] *= beta; then sum_k tmp[i*nj+k] * C[k*nl+j] ---
	movq	-8(%rbp), %rax
	testq	%rax, %rax
	jz	.done_all

	xorl	%r15d, %r15d	# i = 0
.Lsecond_i:
	movq	-32(%rbp), %rax
	testq	%rax, %rax
	jz	.next_second_i

	xorl	%r14d, %r14d	# j = 0
.Lsecond_j:
	# D[i*nl + j] *= beta
	movq	%r15, %rax
	imulq	-32(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-88(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm0
	mulsd	-48(%rbp), %xmm0
	movsd	%xmm0, (%rax)

	# sum over k: tmp[i*nj+k] * C[k*nl+j]
	movq	-16(%rbp), %r13	# k counter
	xorl	%r13d, %r13d
	xorps	%xmm1, %xmm1	# sum = 0.0
.Lsecond_k:
	# tmp[i*nj + k]
	movq	%r15, %rax
	imulq	-16(%rbp), %rax
	addq	%r13, %rax
	shlq	$3, %rax
	movq	-56(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm2

	# C[k*nl + j]
	movq	%r13, %rax
	imulq	-32(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-80(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm3

	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	incq	%r13
	cmpq	-16(%rbp), %r13
	jl	.Lsecond_k

	# add sum to D[i*nl + j]
	movq	%r15, %rax
	imulq	-32(%rbp), %rax
	addq	%r14, %rax
	shlq	$3, %rax
	movq	-88(%rbp), %rcx
	addq	%rcx, %rax
	movsd	(%rax), %xmm0
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rax)

	incq	%r14
	cmpq	-32(%rbp), %r14
	jl	.Lsecond_j

.Lnext_second_i:
	incq	%r15
	cmpq	-8(%rbp), %r15
	jl	.Lsecond_i

.done_all:
	# Epilogue
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm2, .-mm2
