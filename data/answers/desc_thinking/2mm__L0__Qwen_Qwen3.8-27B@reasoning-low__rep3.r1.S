	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Save arguments
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movsd	%xmm0, (%rsp)		# alpha
	movsd	%xmm1, 8(%rsp)		# beta

	# Load pointer arguments from stack
	movq	16(%rbp), %r8		# tmp
	movq	24(%rbp), %r9		# A
	movq	32(%rbp), %r10		# B
	movq	40(%rbp), %r11		# C
	movq	48(%rbp), %rax		# D

	# Precompute strides
	movq	%r13, %rcx
	shlq	$3, %rcx
	movq	%rcx, 16(%rsp)		# nj*8
	movq	%r15, %rcx
	shlq	$3, %rcx
	movq	%rcx, 24(%rsp)		# nl*8

	# ========== Part 1: tmp = alpha * A * B ==========
	xorq	%rdi, %rdi		# i = 0
.Li1:
	cmpq	%r12, %rdi
	jge	.Lp1_done

	xorq	%rbx, %rbx		# j = 0
.Lj1:
	cmpq	%r13, %rbx
	jge	.Lni1

	# rsi = &A[i*nk]
	movq	%rdi, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	leaq	(%r9, %rcx), %rsi

	# rdx = end of A row = &A[i*nk + nk]
	movq	%r14, %rdx
	shlq	$3, %rdx
	leaq	(%rsi, %rdx), %rdx

	# rcx = &B[0*nj + j]
	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r10, %rcx), %rcx

	# B column stride = nj*8
	movq	16(%rsp), %r11

	# acc = 0.0
	xorpd	%xmm0, %xmm0

.Lk1:
	cmpq	%rdx, %rsi
	jge	.Lk1_done

	movsd	(%rsi), %xmm1
	mulsd	(%rcx), %xmm1
	mulsd	(%rsp), %xmm1		# * alpha
	addsd	%xmm1, %xmm0		# acc += ...

	addq	$8, %rsi
	addq	%r11, %rcx

	jmp	.Lk1
.Lk1_done:

	# Store tmp[i*nj + j] = acc
	movq	%rdi, %rcx
	imulq	%r13, %rcx
	addq	%rbx, %rcx
	shlq	$3, %rcx
	movsd	%xmm0, (%r8, %rcx)

	incq	%rbx
	jmp	.Lj1
.Lni1:
	incq	%rdi
	jmp	.Li1
.Lp1_done:

	# ========== Part 2: D = beta * D + tmp * C ==========
	movq	40(%rbp), %r11		# C

	xorq	%rdi, %rdi		# i = 0
.Li2:
	cmpq	%r12, %rdi
	jge	.Lp2_done

	xorq	%rbx, %rbx		# j = 0
.Lj2:
	cmpq	%r15, %rbx
	jge	.Lni2

	# rsi = &tmp[i*nj]
	movq	%rdi, %rcx
	imulq	%r13, %rcx
	shlq	$3, %rcx
	leaq	(%r8, %rcx), %rsi

	# rdx = end of tmp row = &tmp[i*nj + nj]
	movq	%r13, %rdx
	shlq	$3, %rdx
	leaq	(%rsi, %rdx), %rdx

	# rcx = &C[0*nl + j]
	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r11, %rcx), %rcx

	# acc = beta * D[i*nl + j]
	movq	%rdi, %rcx
	imulq	%r15, %rcx
	addq	%rbx, %rcx
	shlq	$3, %rcx
	movsd	(%rax, %rcx), %xmm0
	mulsd	8(%rsp), %xmm0		# * beta

	# C column stride = nl*8
	movq	24(%rsp), %r11

.Lk2:
	cmpq	%rdx, %rsi
	jge	.Lk2_done

	movsd	(%rsi), %xmm1
	mulsd	(%rcx), %xmm1
	addsd	%xmm1, %xmm0		# acc += ...

	addq	$8, %rsi
	addq	%r11, %rcx

	jmp	.Lk2
.Lk2_done:

	# Store D[i*nl + j] = acc
	movq	%rdi, %rcx
	imulq	%r15, %rcx
	addq	%rbx, %rcx
	shlq	$3, %rcx
	movsd	%xmm0, (%rax, %rcx)

	incq	%rbx
	jmp	.Lj2
.Lni2:
	incq	%rdi
	jmp	.Li2
.Lp2_done:

	# Epilogue
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm2, .-mm2
