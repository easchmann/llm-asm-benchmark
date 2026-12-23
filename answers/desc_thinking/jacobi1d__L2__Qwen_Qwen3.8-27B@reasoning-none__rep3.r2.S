	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
	.align 8
.Lconst_one_third:
	.quad	0x3FC5555555555555

	.text
jacobi1d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# tsteps
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# B

	# Load 1/3 constant
	movsd	.Lconst_one_third, %xmm0
	movsd	%xmm0, -16(%rsp)	# save on stack

	# number of interior points: n - 2
	movq	%r13, %rax
	subq	$2, %rax
	movq	%rax, %r11		# r11 = n - 2 (interior count)

	# outer loop over tsteps
	movq	%r12, %rbx		# rbx = tsteps remaining

.jacobi_outer:
	# Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i=1..n-2
	movq	$1, %rcx		# i = 1
	movq	%r11, %rax		# count = n-2

.p1_start:
	# Load A[i-1], A[i], A[i+1]
	movq	%rcx, %r8
	subq	$1, %r8
	shlq	$3, %r8
	addq	%r14, %r8
	movsd	(%r8), %xmm1		# A[i-1]

	movq	%rcx, %r8
	shlq	$3, %r8
	addq	%r14, %r8
	movsd	(%r8), %xmm2		# A[i]

	movq	%rcx, %r8
	addq	$1, %r8
	shlq	$3, %r8
	addq	%r14, %r8
	movsd	(%r8), %xmm3		# A[i+1]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	movsd	-16(%rsp), %xmm0
	mulsd	%xmm0, %xmm1		# B[i] = sum / 3

	# Store B[i]
	movq	%rcx, %r8
	shlq	$3, %r8
	addq	%r15, %r8
	movsd	%xmm1, (%r8)

	# Next i
	addq	$1, %rcx
	decq	%rax
	jne		.p1_start

	# Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i=1..n-2
	movq	$1, %rcx		# i = 1
	movq	%r11, %rax		# count = n-2

.p2_start:
	# Load B[i-1], B[i], B[i+1]
	movq	%rcx, %r8
	subq	$1, %r8
	shlq	$3, %r8
	addq	%r15, %r8
	movsd	(%r8), %xmm1		# B[i-1]

	movq	%rcx, %r8
	shlq	$3, %r8
	addq	%r15, %r8
	movsd	(%r8), %xmm2		# B[i]

	movq	%rcx, %r8
	addq	$1, %r8
	shlq	$3, %r8
	addq	%r15, %r8
	movsd	(%r8), %xmm3		# B[i+1]

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	movsd	-16(%rsp), %xmm0
	mulsd	%xmm0, %xmm1		# A[i] = sum / 3

	# Store A[i]
	movq	%rcx, %r8
	shlq	$3, %r8
	addq	%r14, %r8
	movsd	%xmm1, (%r8)

	# Next i
	addq	$1, %rcx
	decq	%rax
	jne		.p2_start

	# Decrement tsteps
	decq	%rbx
	jne		.jacobi_outer

	# Restore
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popl	%rbp
	ret

	.size	jacobi1d, .-jacobi1d
