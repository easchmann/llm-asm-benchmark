	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp

	# Save arguments
	movq	%rdi, %r11	# tsteps
	movq	%rsi, %r12	# n
	movq	%rdx, %r13	# A
	movq	%rcx, %r14	# B

	# Preload 0.5
	movsd	.LLC0, %xmm1

	# Outer loop
	movq	%r11, %rbx	# rbx = remaining tsteps
	cmpq	$0, %rbx
	je	.Ldone

.Louter:
	decq	%rbx

	# Phase 1: B[i] = 0.5*(A[i-1]+A[i]+A[i+1]) for i=1..n-2
	movq	%r12, %r10	# r10 = n
	decq	%r10		# r10 = n-1
	movq	$1, %r15	# i = 1
	cmpq	%r10, %r15
	jae	.Lphase2_setup

.Lphase1:
	leaq	(%r13,%r15,8), %rax
	movsd	-8(%rax), %xmm0
	addsd	(%rax), %xmm0
	addsd	8(%rax), %xmm0
	mulsd	%xmm1, %xmm0
	leaq	(%r14,%r15,8), %rax
	movsd	%xmm0, (%rax)
	incq	%r15
	cmpq	%r10, %r15
	jb	.Lphase1

.Lphase2_setup:
	# Phase 2: A[i] = 0.5*(B[i-1]+B[i]+B[i+1]) for i=1..n-2
	movq	%r12, %r10
	decq	%r10
	movq	$1, %r15
	cmpq	%r10, %r15
	jae	.Louter_check

.Lphase2:
	leaq	(%r14,%r15,8), %rax
	movsd	-8(%rax), %xmm0
	addsd	(%rax), %xmm0
	addsd	8(%rax), %xmm0
	mulsd	%xmm1, %xmm0
	leaq	(%r13,%r15,8), %rax
	movsd	%xmm0, (%rax)
	incq	%r15
	cmpq	%r10, %r15
	jb	.Lphase2

.Louter_check:
	cmpq	$0, %rbx
	jg	.Louter

.Ldone:
	addq	$8, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
.LLC0:
	.quad	0x3fe0000000000000
	.size	.LLC0, 8

	.size	jacobi1d, .-jacobi1d
