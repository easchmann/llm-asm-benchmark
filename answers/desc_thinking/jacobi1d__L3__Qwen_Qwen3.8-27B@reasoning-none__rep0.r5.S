	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

	# Save callee-saved registers
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Arguments:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B
	movq	%rdi, %r12	# r12 = tsteps
	movq	%rsi, %r13	# r13 = n
	movq	%rdx, %r14	# r14 = A
	movq	%rcx, %r15	# r15 = B

	# Outer loop counter
	movq	%r12, %rbx	# rbx = tsteps
	cmpq	$0, %rbx
	je	.Ldone

.Louter:
	decq	%rbx

	# Phase 1: B[i] = 0.5*(A[i-1] + A[i] + A[i+1]) for i = 1 to n-2
	# i goes from 1 to n-2 inclusive
	movq	$1, %r11		# r11 = i = 1
	cmpq	%r13, %r11		# if i >= n, skip phase 1 (n >= 3 so this won't happen initially, but safe)
	jge	.Lphase2_setup

.Lphase1:
	# Load A[i-1], A[i], A[i+1]
	# A is at r14, i is at r11
	leaq	(%r14, %r11, 8), %rax
	movsd	-8(%rax), %xmm0	# A[i-1]
	addsd	(%rax), %xmm0		# A[i-1] + A[i]
	addsd	8(%rax), %xmm0		# A[i-1] + A[i] + A[i+1]
	# Multiply by 0.5: divide by 2
	mulsd	.LLC0(%rip), %xmm0	# 0.5 * (A[i-1] + A[i] + A[i+1])
	# Store to B[i]
	leaq	(%r15, %r11, 8), %rax
	movsd	%xmm0, (%rax)
	incq	%r11
	cmpq	%r13, %r11		# i < n ? (i goes up to n-2, so i < n-1, i.e., i <= n-2)
	jb	.Lphase1

.Lphase2_setup:
	# Phase 2: A[i] = 0.5*(B[i-1] + B[i] + B[i+1]) for i = 1 to n-2
	movq	$1, %r11		# r11 = i = 1
	cmpq	%r13, %r11
	jge	.Louter_check

.Lphase2:
	leaq	(%r15, %r11, 8), %rax
	movsd	-8(%rax), %xmm0	# B[i-1]
	addsd	(%rax), %xmm0		# B[i-1] + B[i]
	addsd	8(%rax), %xmm0		# B[i-1] + B[i] + B[i+1]
	mulsd	.LLC0(%rip), %xmm0	# 0.5 * (B[i-1] + B[i] + B[i+1])
	leaq	(%r14, %r11, 8), %rax
	movsd	%xmm0, (%rax)
	incq	%r11
	cmpq	%r13, %r11
	jb	.Lphase2

.Louter_check:
	cmpq	$0, %rbx
	jg	.Louter

.Ldone:
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .rodata
	.align 8
.LLC0:
	.quad	0x3fe0000000000000	# 0.5 in double

	.section .text
	.size	jacobi1d, .-jacobi1d
