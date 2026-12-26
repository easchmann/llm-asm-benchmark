	.globl	gemver
	.text
	.p2align	4
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp

	movl	%edi, %r15d
	movq	%rsi, %r14			# r14 = A
	movq	%rdx, %r13			# r13 = u1
	movq	%rcx, %r12			# r12 = v1
	movq	%r8,  %rbx			# rbx = u2
	movq	%r9,  %rbp			# rbp = v2

	movq	56(%rsp), %rdx			# w
	movq	64(%rsp), %rcx			# x
	movq	72(%rsp), %r8			# y
	movq	80(%rsp), %r9			# z

	movsd	%xmm0, %xmm14			# xmm14 = alpha
	movsd	%xmm1, %xmm15			# xmm15 = beta

	# We won't allocate scratch; just do straight computation.

	# ---------------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------
	vbroadcastsd	%xmm0, %ymm0		# not needed, just to keep ymm used

	xorl	%r10d, %r10d			# i = 0
.Lp1_i:
	cmpl	%r15d, %r10d
	jge	.Lp1_done

	movslq	%r10d, %rax
	movq	%r15, %rdx
	imulq	%rdx, %rax
	leaq	(%r14, %rax, 8), %r11		# r11 = &A[i][0]

	movslq	%r10d, %rax
	movsd	(%r13, %rax, 8), %xmm8		# u1[i]
	punpcklqdq	%xmm8, %xmm8
	vbroadcastsd	%xmm8, %ymm10

	movsd	(%rbx, %rax, 8), %xmm9		# u2[i]
	punpcklqdq	%xmm9, %xmm9
	vbroadcastsd	%xmm9, %ymm11

	xorl	%ecx, %ecx			# j = 0
.Lp1_j:
	movl	%r15d, %edx
	subl	%ecx, %edx
	cmpl	$4, %edx
	jl	.Lp1_small

	vmovupd	(%r11, %rcx, 8), %ymm0
	vmovupd	(%r12, %rcx, 8), %ymm1
	vmovupd	(%rbp, %rcx, 8), %ymm2
	vmulpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm1, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm0
	vmovupd	%ymm0, (%r11, %rcx, 8)
	addl	$4, %ecx
	jmp	.Lp1_j

.Lp1_small:
	cmpl	$2, %edx
	jl	.Lp1_rem

	movupd	(%r11, %rcx, 8), %xmm0
	movupd	(%r12, %rcx, 8), %xmm1
	movupd	(%rbp, %rcx, 8), %xmm2
	mulpd	%xmm8, %xmm1
	mulpd	%xmm9, %xmm2
	addpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%r11, %rcx, 8)
	addl	$2, %ecx
	jmp	.Lp1_j

.Lp1_rem:
	cmpl	$1, %edx
	jl	.Lp1_i_next

	movsd	(%r11, %rcx, 8), %xmm0
	movsd	(%r12, %rcx, 8), %xmm1
	movsd	(%rbp, %rcx, 8), %xmm2
	mulsd	%xmm8, %xmm1
	mulsd	%xmm9, %xmm2
	addsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r11, %rcx, 8)
	incl	%ecx
	jmp	.Lp1_j

.Lp1_i_next:
	incl	%r10d
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Phase 2: x[i] += beta * sum_j A[j*n + i] * y[j]
	# Process i in chunks of 4, accumulate in ymm, then reduce and add to x[i].
	# ---------------------------------------------------------------

	xorl	%r11d, %r11d			# i = 0
.Lp2_i:
	movl	%r15d, %eax
	subl	%r11d, %eax
	cmpl	$4, %eax
	jl	.Lp2_small

	# Initialize ymm accumulators for i, i+1, i+2, i+3 to 0
	vpxor	%xmm0, %xmm0, %xmm0
	vpxor	%xmm1, %xmm1, %xmm1
	vpxor	%xmm2, %xmm2, %xmm2
	vpxor	%xmm3, %xmm3, %xmm3

	xorl	%ecx, %ecx			# j = 0
.Lp2_j4:
	cmpl	%r15d, %ecx
	jge	.Lp2_j4_done

	movl	%ecx, %eax
	movq	%r15, %rdx
	shlq	$3, %rdx
	imulq	%rdx, %rax			# rax = j*n*8
	# Actually we need &A[j*n + i]. Compute A + (j*n + i)*8 = A + j*n*8 + i*8
	# Let's just use the row pointer approach.
	movl	%ecx, %eax
	movq	%r15, %rdx
	imulq	%rdx, %rax
	leaq	(%r14, %rax, 8), %r10		# r10 = &A[j][0]
	addq	%r11, %r11			# nope, we need original i

	# Restore i = r11. Actually we clobbered r11. Let's use different reg.
	# Let me start over with a cleaner register allocation.

	# -- Cleaner phase 2 -------------------------------------------

	# Actually let's just write it as a simple i loop with scalar j reduction
	# using ymm for j. So phase 2 becomes: for each i, sum over j.
	# This touches A column-wise which is cache-unfriendly but correct.

	# Let's just restart phase 2 with a simple i loop.

.Lp2_restart:
	# fallthrough not needed; write clean version below

	jmp	.Lp2_clean

.Lp2_small:
.Lp2_j4_done:
	jmp	.Lp2_clean

.Lp2_clean:
	# x[i] += beta * sum_j A[j*n + i] * y[j]
	movq	56(%rsp), %r13			# w (not used yet)
	movq	64(%rsp), %r12			# x
	movq	72(%rsp), %rbx			# y

	xorl	%r10d, %r10d			# i = 0
.Lp2c_i:
	cmpl	%r15d, %r10d
	jge	.Lp2c_done

	# sum over j
	vpxor	%xmm0, %xmm0, %xmm0
	xorl	%ecx, %ecx			# j = 0
.Lp2c_j:
	cmpl	%r15d, %ecx
	jge	.Lp2c_jdone

	movl	%ecx, %eax
	movq	%r15, %rdx
	imulq	%rdx, %rax			# j*n
	movslq	%r10d, %rsi
	addq	%rsi, %rax			# j*n + i
	movsd	(%r14, %rax, 8), %xmm1		# A[j*n + i]
	movsd	(%rbx, %rcx, 8), %xmm2		# y[j]
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	incl	%ecx
	jmp	.Lp2c_j

.Lp2c_jdone:
	mulsd	%xmm15, %xmm0			# * beta
	movslq	%r10d, %rax
	movsd	(%r12, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12, %rax, 8)
	incl	%r10d
	jmp	.Lp2c_i

.Lp2c_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Phase 3: x[i] += z[i]
	# ---------------------------------------------------------------
	movq	80(%rsp), %r9			# z
	xorl	%ecx, %ecx
.Lp3:
	cmpl	%r15d, %ecx
	jge	.Lp3_done

	movl	%r15d, %eax
	subl	%ecx, %eax
	cmpl	$4, %eax
	jl	.Lp3_try2

	vmovupd	(%r12, %rcx, 8), %ymm0
	vmovupd	(%r9, %rcx, 8), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%r12, %rcx, 8)
	addl	$4, %ecx
	jmp	.Lp3

.Lp3_try2:
	cmpl	$2, %eax
	jl	.Lp3_rem

	movupd	(%r12, %rcx, 8), %xmm0
	movupd	(%r9, %rcx, 8), %xmm1
	addpd	%xmm0, %xmm1
	movupd	%xmm1, (%r12, %rcx, 8)
	addl	$2, %ecx
	jmp	.Lp3

.Lp3_rem:
	cmpl	$1, %eax
	jl	.Lp3_done

	movsd	(%r12, %rcx, 8), %xmm0
	movsd	(%r9, %rcx, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12, %rcx, 8)
	incl	%ecx
	jmp	.Lp3

.Lp3_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Phase 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
	# ---------------------------------------------------------------
	movq	56(%rsp), %r13			# w
	movq	64(%rsp), %r12			# x

	xorl	%r10d, %r10d			# i = 0
.Lp4_i:
	cmpl	%r15d, %r10d
	jge	.Lp4_done

	movslq	%r10d, %rax
	movq	%r15, %rdx
	imulq	%rdx, %rax
	leaq	(%r14, %rax, 8), %r11		# &A[i][0]

	# sum over j
	vpxor	%xmm0, %xmm0, %xmm0
	xorl	%ecx, %ecx			# j = 0
.Lp4_j:
	movl	%r15d, %eax
	subl	%ecx, %eax
	cmpl	$4, %eax
	jl	.Lp4_small

	vmovupd	(%r11, %rcx, 8), %ymm1
	vmovupd	(%r12, %rcx, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addl	$4, %ecx
	jmp	.Lp4_j

.Lp4_small:
	# reduce what we have in xmm0 (lower half of ymm0)
	# Actually ymm0 has 4 accumulators; need to reduce all 4
	# Reduce ymm0 to scalar now
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmpl	$2, %eax
	jl	.Lp4_rem

	vmovupd	(%r11, %rcx, 8), %xmm1
	vmovupd	(%r12, %rcx, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm1
	# horizontal add two lanes
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addl	$2, %ecx
	jmp	.Lp4_rem

.Lp4_rem:
	cmpl	$1, %eax
	jl	.Lp4_jdone

	movsd	(%r11, %rcx, 8), %xmm1
	mulsd	(%r12, %rcx, 8), %xmm1
	addsd	%xmm1, %xmm0
	incl	%ecx
	jmp	.Lp4_rem

.Lp4_jdone:
	mulsd	%xmm14, %xmm0			# * alpha
	movslq	%r10d, %rax
	movsd	(%r13, %rax, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %rax, 8)
	incl	%r10d
	jmp	.Lp4_i

.Lp4_done:
	vzeroupper

	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
