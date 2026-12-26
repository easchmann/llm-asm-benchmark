	.globl	gemver
	.text
	.p2align	4
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# 6 pushes, so stack args are at 48,56,64,72 after 5 pushes:
	# We pushed rbx,r12,r13,r14,r15 = 5 pushes -> stack offset 8*5=40 for ret
	# Actually after 5 pushes, ret is at 40, then args at 48,56,64,72.
	# Let me recount: push %rbx(0),%r12(8),%r13(16),%r14(24),%r15(32)
	# After 5 pushes: ret at 40(%rsp), arg7(w) at 48, arg8(x) at 56, arg9(y) at 64, arg10(z) at 72.

	# Registers:
	# rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	movq	%rdi, %r15			# r15 = n
	movsd	%xmm0, %xmm14			# xmm14 = alpha
	movsd	%xmm1, %xmm15			# xmm15 = beta

	movq	%rsi, %r14			# r14 = A
	movq	%rdx, %r13			# r13 = u1
	movq	%rcx, %r12			# r12 = v1
	movq	%r8,  %rbx			# rbx = u2
	movq	%r9,  %r11			# r11 = v2 (will be moved)

	movq	48(%rsp), %r10			# r10 = w
	movq	56(%rsp), %r9			# r9  = x
	movq	64(%rsp), %r8			# r8  = y
	movq	72(%rsp), %rcx			# rcx = z

	# Save w,x,y,z and v2 into callee-saved regs we don't need after P1
	# We need them in P3 and P4.
	# Use xmm12/13? Better use stack frame.

	# Allocate 32 bytes to store w,x,y,z pointers
	subq	$48, %rsp
	movq	%r10, 0(%rsp)			# 0(%rsp) = w
	movq	%r9,  8(%rsp)			# 8(%rsp) = x
	movq	%r8,  16(%rsp)			# 16(%rsp)= y
	movq	%rcx, 24(%rsp)			# 24(%rsp)= z
	movq	%r11, 32(%rsp)			# 32(%rsp)= v2

	# ---------------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------------
	xorl	%r10d, %r10d			# i = 0
	movq	32(%rsp), %r11			# r11 = v2

.Lp1_i:
	movq	%r10d, %eax
	cmpq	%r15, %r10
	jae	.Lp1_done

	a16:
	movslq	%r10d, %rax
	movq	%r15, %rdx
	imulq	%rdx, %rax			# rax = i*n
	leaq	(%r14, %rax, 8), %r10_		# placeholder

	movslq	%r10d, %rax
	movsd	(%r13, %rax, 8), %xmm8		# u1[i]
	vbroadcastsd	%xmm8, %ymm10

	movsd	(%rbx, %rax, 8), %xmm9		# u2[i]
	vbroadcastsd	%xmm9, %ymm11

	# Need &A[i][0] in r13 temporarily? No, r13 is u1. Use rcx or rdx.
	movslq	%r10d, %rax
	movq	%r15, %rdx
	imulq	%rdx, %rax
	leaq	(%r14, %rax, 8), %rcx		# rcx = &A[i][0]

	xorl	%edx, %edx			# j = 0
	jmp	.Lp1_j_test

.Lp1_j_loop:
	vmovupd	(%rcx, %rdx, 8), %ymm0
	vmovupd	(%r12, %rdx, 8), %ymm1
	vmovupd	(%r11, %rdx, 8), %ymm2
	vmulpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm1, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm0
	vmovupd	%ymm0, (%rcx, %rdx, 8)
	addq	$4, %rdx

.Lp1_j_test:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$4, %rax
	jae	.Lp1_j_loop

	# tail 1..3
	cmpq	$2, %rax
	jae	.Lp1_tail2

	cmpq	$1, %rax
	jae	.Lp1_tail1
	jmp	.Lp1_i_next

.Lp1_tail2:
	movupd	(%rcx, %rdx, 8), %xmm0
	movupd	(%r12, %rdx, 8), %xmm1
	movupd	(%r11, %rdx, 8), %xmm2
	mulpd	%xmm8, %xmm1
	mulpd	%xmm9, %xmm2
	addpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%rcx, %rdx, 8)
	addq	$2, %rdx
	# fall through to tail1 remainder (1 more if needed)

.Lp1_tail1:
	# Check if there is still 1 more, but after tail2, rdx increased by 2
	jmp	.Lp1_j_test_tail1

.Lp1_j_test_tail1:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$1, %rax
	jb	.Lp1_i_next

	movsd	(%rcx, %rdx, 8), %xmm0
	movsd	(%r12, %rdx, 8), %xmm1
	movsd	(%r11, %rdx, 8), %xmm2
	mulsd	%xmm8, %xmm1
	mulsd	%xmm9, %xmm2
	addsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%rcx, %rdx, 8)
	incq	%rdx
	# continue to check if more? no, at most 3 in tail.

.Lp1_i_next:
	incq	%r10
	jmp	.Lp1_i

.Lp1_done:
	# no vzeroupper needed yet, or do it
	# ---------------------------------------------------------------
	# Phase 2: x[i] += beta * sum_j A[j*n + i] * y[j]
	# Phase 3: x[i] += z[i]
	# We can combine? No, x must be added in order. Let's do separately.

	# Actually we can combine P2 and P3 into a single pass if we are careful,
	# but since z[i] is added to x[i] AFTER the whole P2 sum, and P2 loops j for each i,
	# we can just add z[i] to x[i] at the end of each i iteration in P2.

	# x = 8(%rsp), y = 16(%rsp), z = 24(%rsp)

	movq	8(%rsp), %r12			# r12 = x
	movq	16(%rsp), %r11			# r11 = y
	movq	24(%rsp), %rcx			# rcx = z

	xorl	%r10d, %r10d			# i = 0

.Lp2_i_loop:
	movslq	%r10d, %rax
	cmpq	%r15, %rax
	jae	.Lp2_done

	# accumulate sum of A[j*n + i]*y[j] over j
	vpxor	%xmm0, %xmm0, %xmm0
	movslq	%r10d, %rdx			# rdx = i

	xorl	%ecx, %ecx			# j = 0
	jmp	.Lp2_j_test

.Lp2_j_loop:
	movq	%rcx, %rax
	imulq	%r15, %rax
	addq	%rdx, %rax
	vmovsd	(%r14, %rax, 8), %xmm1
	vmovsd	(%r11, %rcx, 8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx

.Lp2_j_test:
	cmpq	%r15, %rcx
	jb	.Lp2_j_loop

	# x[i] += beta * sum
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%r12, %rdx, 8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	# add z[i]
	movq	24(%rsp), %rcx
	vmovsd	(%rcx, %rdx, 8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12, %rdx, 8)

	incq	%r10
	jmp	.Lp2_i_loop

.Lp2_done:
	vzeroupper

	# ---------------------------------------------------------------
	# Phase 4: w[i] += alpha * sum_j A[i*n + j] * x[j]
	# w = 0(%rsp), x = 8(%rsp)
	# ---------------------------------------------------------------
	movq	0(%rsp), %r13			# r13 = w
	movq	8(%rsp), %r12			# r12 = x

	xorl	%r10d, %r10d			# i = 0

.Lp4_i_loop:
	movslq	%r10d, %rax
	cmpq	%r15, %rax
	jae	.Lp4_done

	movslq	%r10d, %rax
	imulq	%r15, %rax
	leaq	(%r14, %rax, 8), %rcx		# rcx = &A[i][0]

	vpxor	%xmm0, %xmm0, %xmm0		# acc = 0
	xorl	%edx, %edx			# j = 0
	jmp	.Lp4_j_test

.Lp4_j_loop4:
	vmovupd	(%rcx, %rdx, 8), %ymm1
	vmovupd	(%r12, %rdx, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rdx

.Lp4_j_test:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$4, %rax
	jae	.Lp4_j_loop4

	# tail reduce 0..3
	# First reduce ymm0 to scalar
	vextractf128	$1, %ymm0, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	# tail 2
	cmpq	$2, %rax
	jae	.Lp4_tail2

	cmpq	$1, %rax
	jae	.Lp4_tail1
	jmp	.Lp4_j_done

.Lp4_tail2:
	vmovupd	(%rcx, %rdx, 8), %xmm1
	vmovupd	(%r12, %rdx, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$2, %rdx

.Lp4_tail1:
	jmp	.Lp4_j_test2

.Lp4_j_test2:
	movq	%r15, %rax
	subq	%rdx, %rax
	cmpq	$1, %rax
	jb	.Lp4_j_done

	vmovsd	(%rcx, %rdx, 8), %xmm1
	vmulsd	(%r12, %rdx, 8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rdx

.Lp4_j_done:
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	(%r13, %rdx, 8), %xmm1   # oops, use i index
	movslq	%r10d, %rax
	vmovsd	(%r13, %rax, 8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13, %rax, 8)

	incq	%r10
	jmp	.Lp4_i_loop

.Lp4_done:
	vzeroupper

	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
