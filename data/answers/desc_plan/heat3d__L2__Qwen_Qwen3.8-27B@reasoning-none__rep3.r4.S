	.text
	.globl heat3d
	.type  heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	movq	%rdi, %r14
	movq	%rsi, %r15
	movq	%rdx, %r12
	movq	%rcx, %r13

	# row_stride = n * 8
	movq	%r15, %rbx
	shlq	$3, %rbx

	# plane_stride = n * n * 8
	movq	%r15, %r11
	imulq	%r15, %r11
	shlq	$3, %r11
	movq	%r11, %rbp

	cmpq	$0, %r14
	jle	.Ldone

.Ltsteps:
	# Pass 1: A -> B
	movq	%r12, %r8
	movq	%r13, %r9
	jmp	.Lpass

.Lpass2:
	# Pass 2: B -> A
	movq	%r13, %r8
	movq	%r12, %r9

.Lpass:
	movq	$1, %r10
	leaq	-2(%r15), %r11

.Li:
	movq	%r10, %r12
	imulq	%rbp, %r12

	movq	$1, %r13
	leaq	-2(%r15), %r14

.Lj:
	movq	%r13, %r15
	imulq	%rbx, %r15
	addq	%r12, %r15

	movq	$1, %r10
	leaq	-1(%r15), %rax

.Lk:
	movq	%r10, %r11
	shlq	$3, %r11
	addq	%r15, %r11

	movsd	(%r8, %r11, 1), %xmm0

	movsd	(%r8, %r11, 1), %xmm1
	addq	%rbp, %r11
	movsd	(%r8, %r11, 1), %xmm2
	subq	%rbp, %r11

	movsd	(%r8, %r11, 1), %xmm3
	subq	%rbp, %r11
	movsd	(%r8, %r11, 1), %xmm4
	addq	%rbp, %r11

	movsd	(%r8, %r11, 1), %xmm5
	addq	%rbx, %r11
	movsd	(%r8, %r11, 1), %xmm6
	subq	%rbx, %r11

	movsd	(%r8, %r11, 1), %xmm7
	subq	%rbx, %r11
	movsd	(%r8, %r11, 1), %xmm8
	addq	%rbx, %r11

	movsd	(%r8, %r11, 1), %xmm9
	addq	$8, %r11
	movsd	(%r8, %r11, 1), %xmm10
	subq	$16, %r11
	movsd	(%r8, %r11, 1), %xmm11
	addq	$16, %r11

	# D_i = xmm2 + xmm4 - 2*xmm1
	# D_j = xmm6 + xmm8 - 2*xmm1
	# D_k = xmm10 + xmm11 - 2*xmm1

	addsd	%xmm2, %xmm4, %xmm2
	addsd	%xmm6, %xmm8, %xmm6
	addsd	%xmm10, %xmm11, %xmm10

	# 2*center
	# Use immediate or constant
	# Let's load 2.0
	movsd	$2.0, %xmm12
	mulsd	%xmm1, %xmm12

	subsd	%xmm12, %xmm2
	subsd	%xmm12, %xmm6
	subsd	%xmm12, %xmm10

	addsd	%xmm2, %xmm6, %xmm2
	addsd	%xmm2, %xmm10, %xmm2

	# 0.125 * sum
	movsd	$0.125, %xmm13
	mulsd	%xmm13, %xmm2

	# result = center + 0.125 * sum
	addsd	%xmm1, %xmm2

	# Store
	movq	%r10, %r11
	shlq	$3, %r11
	addq	%r15, %r11
	storesd	%xmm2, (%r9, %r11, 1)

	addq	$1, %r10
	cmpq	%rax, %r10
	jle	.Lk

	addq	$1, %r13
	cmpq	%r14, %r13
	jle	.Lj

	addq	$1, %r10
	cmpq	%r11, %r10
	jle	.Li

	jmp	.Lpass2

	decq	%r14
	jg	.Ltsteps

.Ldone:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size heat3d, .-heat3d
