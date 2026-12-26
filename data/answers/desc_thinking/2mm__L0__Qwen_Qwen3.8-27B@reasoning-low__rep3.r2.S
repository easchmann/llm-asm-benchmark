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
	subq	$40, %rsp

	# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl
	#        xmm0=alpha, xmm1=beta
	#        r8=tmp, r9=A
	#        8(%rbp)=B, 16(%rbp)=C, 24(%rbp)=D

	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl

	movsd	%xmm0, -8(%rsp)		# alpha
	movsd	%xmm1, -16(%rsp)		# beta

	movq	8(%rbp), %r11		# B
	movq	16(%rbp), %r10		# C
	# r8 = tmp, r9 = A

	# Precompute strides (bytes)
	movq	%r13, %rcx
	shlq	$3, %rcx
	movq	%rcx, -24(%rsp)		# nj*8
	movq	%r15, %rcx
	shlq	$3, %rcx
	movq	%rcx, -32(%rsp)		# nl*8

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

	# rdx = end of A row (sentinel)
	movq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rsi, %rax), %rdx

	# rcx = &B[j]
	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r11, %rcx), %rcx

	# rax = nj*8 (B column stride)
	movq	-24(%rsp), %rax

	# acc = 0
	xorpd	%xmm0, %xmm0

.Lk1:
	cmpq	%rdx, %rsi
	jge	.Lk1_done
	movsd	(%rsi), %xmm1
	mulsd	(%rcx), %xmm1
	mulsd	-8(%rsp), %xmm1		# * alpha
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	%rax, %rcx
	jmp	.Lk1
.Lk1_done:

	# Store tmp[i*nj + j]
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
	movq	24(%rbp), %rax		# D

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

	# rdx = end of tmp row (sentinel)
	movq	-24(%rsp), %rcx		# nj*8
	leaq	(%rsi, %rcx), %rdx

	# rcx = &C[j]
	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r10, %rcx), %rcx

	# r11 = nl*8 (C column stride)
	movq	-32(%rsp), %r11

	# acc = beta * D[i*nl + j]
	movq	%rdi, %rcx
	imulq	%r15, %rcx
	addq	%rbx, %rcx
	shlq	$3, %rcx
	movsd	(%rax, %rcx), %xmm0
	mulsd	-16(%rsp), %xmm0		# * beta

.Lk2:
	cmpq	%rdx, %rsi
	jge	.Lk2_done
	movsd	(%rsi), %xmm1
	mulsd	(%rcx), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	%r11, %rcx
	jmp	.Lk2
.Lk2_done:

	# Store D[i*nl + j]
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
	addq	$40, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size mm2, .-mm2
