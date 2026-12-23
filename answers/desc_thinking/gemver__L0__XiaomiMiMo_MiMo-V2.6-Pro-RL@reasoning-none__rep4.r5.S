	.globl	gemver
	.text
	.p2align	4
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# After 5 pushes, ret is at 40(%rsp), 
	# w = 48(%rsp), x = 56(%rsp), y = 64(%rsp), z = 72(%rsp)

	movq	%rdi, %r15			# r15 = n
	movsd	%xmm0, %xmm14			# xmm14 = alpha
	movsd	%xmm1, %xmm15			# xmm15 = beta

	movq	%rsi, %r14			# r14 = A
	movq	%rdx, %r13			# r13 = u1
	movq	%rcx, %r12			# r12 = v1
	movq	%r8,  %rbx			# rbx = u2

	# Move v2 and w, x, y, z into callee-saved/stack as need
	movq	%r9,  %r11			# r11 = v2 (temp)

	# Allocate 40 bytes to store w, x, y, z, v2
	subq	$48, %rsp
	movq	%r11, 32(%rsp)			# 32(%rsp) = v2
	movq	48+8(%rsp), %r10		# but stack pivoted...
	# Recalculate: after subq $48, w is at 48+48 = 96(%rsp), x at 104, y at 112, z at 120
	movq	96(%rsp), %r10			# r10 = w
	movq	104(%rsp), %r11			# r11 = x
	movq	112(%rsp), %rcx			# rcx = y
	movq	120(%rsp), %rdx			# rdx = z

	movq	%r10, 0(%rsp)			# 0(%rsp) = w
	movq	%r11, 8(%rsp)			# 8(%rsp) = x
	movq	%rcx, 16(%rsp)			# 16(%rsp) = y
	movq	%rdx, 24(%rsp)			# 24(%rsp) = z

	# ---------------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------
	xorl	%r10d, %r10d			# i = 0

.Lp1_outer:
	cmpq	%r15, %r10
	jae	.Lp1_done

	# Get u1[i], u2[i]
	movslq	%r10d, %rax
	movsd	(%r13, %rax, 8), %xmm8		# u1[i]
	vbroadcastsd	%xmm8, %ymm10

	movsd	(%rbx, %rax, 8), %xmm9		# u2[i]
	vbroadcastsd	%xmm9, %ymm11

	# rcx = &A[i][0] = A + i*n*8
	movslq	%r10d, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %rcx		# rcx = &A[i][0]

	movq	32(%rsp), %r11			# r11 = v2

	xorl	%edx, %edx			# j = 0

.Lp1_j_loop:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$4, %rax
	jb	.Lp1_j_tail

	vmovupd	(%rcx, %rdx, 8), %ymm0
	vmovupd	(%r12, %rdx, 8), %ymm1		# v1[j..j+3]
	vmovupd	(%r11, %rdx, 8), %ymm2		# v2[j..j+3]
	vmulpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm1, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm0
	vmovupd	%ymm0, (%rcx, %rdx, 8)
	addq	$4, %rdx
	jmp	.Lp1_j_loop

.Lp1_j_tail:
	cmpq	$2, %rax
	jae	.Lp1_j_tail2
	cmpq	$1, %rax
	jae	.Lp1_j_tail1
	jmp	.Lp1_i_increment

.Lp1_j_tail2:
	movupd	(%rcx, %rdx, 8), %xmm0
	movupd	(%r12, %rdx, 8), %xmm1
	movupd	(%r11, %rdx, 8), %xmm2
	mulpd	%xmm8, %xmm1
	mulpd	%xmm9, %xmm2
	addpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rcx, %rdx, 8)
	addq	$2, %rdx
	subq	$2, %rax
	# fall through to tail1

.Lp1_j_tail1:
	testq	%rax, %rax
	jz	.Lp1_i_increment
	movsd	(%rcx, %rdx, 8), %xmm0
	movsd	(%r12, %rdx, 8), %xmm1
	movsd	(%r11, %rdx, 8), %xmm2
	mulsd	%xmm8, %xmm1
	mulsd	%xmm9, %xmm2
	addsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %rdx, 8)

.Lp1_i_increment:
	incq	%r10
	jmp	.Lp1_outer

.Lp1_done:
	# ---------------------------------------------------------------
	# Phase 2 & 3: x[i] += beta * sum_j A[j*n + i] * y[j]; then x[i] += z[i]
	# We do Phase 3 inside Phase 2 loop to save a pass.
	# ---------------------------------------------------------------
	movq	8(%rsp), %r12			# r12 = x
	movq	16(%rsp), %r11			# r11 = y
	movq	24(%rsp), %rcx			# rcx = z

	xorl	%r10d, %r10d			# i = 0

.Lp2_i_loop:
	cmpq	%r15, %r10
	jae	.Lp2_done

	# Accumulate sum over j of A[j*n + i] * y[j]
	# We can vectorize along j since A[j*n + i] is column access (stride n)
	# Scalar accumulation is simplest and correct

	pxor	%xmm0, %xmm0			# acc = 0 (use pxor for integer zero in xmm)
	# Better to just start accumulator as doubles
	vpxord	%xmm0, %xmm0, %xmm0		# acc = 0.0

	xorl	%edx, %edx			# j = 0

.Lp2_j_loop:
	movq	%rdx, %rax
	imulq	%r15, %rax
	addq	%r10, %rax			# rax = j*n + i
	vmovsd	(%r14, %rax, 8), %xmm1		# A[j*n+i]
	vmovsd	(%r11, %rdx, 8), %xmm2		# y[j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rdx
	cmpq	%r15, %rdx
	jb	.Lp2_j_loop

	# sum in xmm0
	vmulsd	%xmm15, %xmm0, %xmm0		# beta * sum
	vmovsd	(%r12, %r10, 8), %xmm1		# x[i]
	vaddsd	%xmm0, %xmm1, %xmm1

	# Add z[i]
	vmovsd	(%rcx, %r10, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	vmovsd	%xmm1, (%r12, %r10, 8)		# x[i] = updated

	incq	%r10
	jmp	.Lp2_i_loop

.Lp2_done:
	# ---------------------------------------------------------------
	# Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
	# ---------------------------------------------------------------
	movq	0(%rsp), %r13			# r13 = w
	movq	8(%rsp), %r12			# r12 = x (x has been updated)

	xorl	%r10d, %r10d			# i = 0

.Lp4_outer:
	cmpq	%r15, %r10
	jae	.Lp4_done

	# rcx = &A[i][0]
	movslq	%r10d, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %rcx

	vpxord	%xmm0, %xmm0, %xmm0		# acc = 0.0 in ymm scale
	# Use ymm for vectorized sum
	vpxord	%ymm0, %ymm0, %ymm0		# ymm acc = 0

	xorl	%edx, %edx			# j = 0

.Lp4_j_loop:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$4, %rax
	jb	.Lp4_j_tail

	vmovupd	(%rcx, %rdx, 8), %ymm1
	vmovupd	(%r12, %rdx, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rdx
	jmp	.Lp4_j_loop

.Lp4_j_tail:
	# Horizontal reduce ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %ymm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	cmpq	$2, %rax
	jae	.Lp4_tail2
	cmpq	$1, %rax
	jae	.Lp4_tail1
	jmp	.Lp4_j_final

.Lp4_tail2:
	movupd	(%rcx, %rdx, 8), %xmm1
	movupd	(%r12, %rdx, 8), %xmm2
	mulpd	%xmm1, %xmm2, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$2, %rdx
	subq	$2, %rax

.Lp4_tail1:
	testq	%rax, %rax
	jz	.Lp4_j_final
	vmovsd	(%rcx, %rdx, 8), %xmm1
	vmulsd	(%r12, %rdx, 8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lp4_j_final:
	vmulsd	%xmm14, %xmm0, %xmm0		# alpha * sum
	vmovsd	(%r13, %r10, 8), %xmm1		# w[i]
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13, %r10, 8)		# w[i] = updated

	incq	%r10
	jmp	.Lp4_outer

.Lp4_done:
	vzeroupper

	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
