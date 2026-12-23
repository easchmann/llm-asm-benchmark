	.file	"jacobi1d.S"
	.globl	jacobi1d
	.type	jacobi1d, @function

	.section .rodata
.LC0:
	.long	1065353216
	.long	1065353216
	.long	1065353216
	.long	1065353216
	.size	.LC0, 16

	.text
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save arguments in callee-saved registers
	movq	%rdi, %r15	# tsteps
	movq	%rsi, %r14	# n
	movq	%rdx, %r13	# A
	movq	%rcx, %r12	# B

	# halfsteps = 2 * tsteps
	movq	%r15, %rdi
	salq	$1, %rdi		# rdi = 2 * tsteps

	# Load 3.0 into ymm2 (broadcast to 4 lanes)
	vmovupd	.LC0(%rip), %ymm2

.L1:
	testq	%rdi, %rdi
	jle	.L2

	# Source in r13, dest in r12 (initially A->B, then swapped)

	# Compute r8 = 1 + ((n-2) & -4)
	# This is the end index for the vector part (exclusive)
	movq	%r14, %rax
	subq	$2, %rax		# n - 2
	andq	$-4, %rax		# (n-2) & -4
	addq	$1, %rax		# 1 + (n-2) & -4
	movq	%rax, %r8

	# r9 = n - 1 (end of interior, exclusive)
	movq	%r14, %r9
	decq	%r9			# r9 = n - 1

	# Vector part: i from 1 while i < r8, step 4
	movq	$1, %rax		# i = 1

.Lvec1:
	cmpq	%r8, %rax
	jge	.Lscalarm

	# rdx = 8 * (i - 1)
	movq	%rax, %rdx
	imulq	$8, %rdx		# 8 * i
	subq	$8, %rdx		# 8 * (i - 1)

	# rbx = src + 8*(i-1)
	movq	%r13, %rbx
	addq	%rdx, %rbx

	# Load three overlapping vectors
	vmovupd	(%rbx), %ymm0		# A[i-1..i+2]
	vmovupd	8(%rbx), %ymm1		# A[i..i+3]
	vmovupd	16(%rbx), %ymm3		# A[i+1..i+4]

	# Add them together
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	# Divide by 3.0
	vdivpd	%ymm2, %ymm0, %ymm0

	# Store to dst[i..i+3]
	# dst + 8*i
	movq	%rax, %rdx
	imulq	$8, %rdx		# 8 * i
	addq	%r12, %rdx		# dst + 8*i
	vmovupd	%ymm0, (%rdx)

	addq	$4, %rax		# i += 4
	jmp	.Lvec1

.Lscalarm:
	# Scalar part: i from rax while i < r9 (= n-1)
	cmpq	%r9, %rax
	jge	.Lendscal

	movq	%rax, %rdx
	imulq	$8, %rdx		# 8 * i
	subq	$8, %rdx		# 8 * (i - 1)
	addq	%r13, %rdx		# src + 8*(i-1)

	vmovsd	(%rdx), %xmm0		# A[i-1]
	vmovsd	8(%rdx), %xmm1		# A[i]
	vmovsd	16(%rdx), %xmm3		# A[i+1]

	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

	# Divide by 3.0 (use the low 128 bits of ymm2)
	vdivsd	%ymm2, %xmm0, %xmm0

	# Store to dst[i]
	movq	%rax, %rdx
	imulq	$8, %rdx		# 8 * i
	addq	%r12, %rdx		# dst + 8*i
	vmovsd	%xmm0, (%rdx)

	addq	$1, %rax		# i += 1
	cmpq	%r9, %rax
	jl	.Lscalarm

.Lendscal:
	# Swap source and dest
	xchgq	%r13, %r12

	decq	%rdi
	jmp	.L1

.L2:
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size	jacobi1d, .-jacobi1d
