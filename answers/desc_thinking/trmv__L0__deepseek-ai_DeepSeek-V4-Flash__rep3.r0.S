	.globl trmv
	.text
trmv:
	# System V calling convention:
	# rdi = n, rsi = L, rdx = x, rcx = y

	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved (xmm regs aren't needed across calls here)
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		# n
	movq	%rsi, %r12		# L
	movq	%rdx, %r13		# x
	movq	%rcx, %r14		# y

	# Use vector width: process 4 doubles per loop, C fallback for remainder
	xorq	%r8, %r8		# i = 0

i_loop:
	cmpq	%r15, %r8
	jge	.done

	# Compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]

	# We'll use a scalar dot product — vectorized per row is fine.
	# But for simplicity and correctness, start with scalar code first.

	movq	%r8, %r9		# j = 0
	xorpd	%xmm0, %xmm0		# sum = 0.0

	# compute L row offset: i*n
	movq	%r8, %rax
	imulq	%r15, %rax		# rax = i*n
	movq	%rax, %r10		# row_offset

j_loop:
	cmpq	%r8, %r9
	jg	.endj

	# load L[i*n + j]
	leaq	(%r12,%r10,8), %r11	# L + (i*n)*8
	movq	(%r11,%r9,8), %xmm1	# L[offset + j]
	# load x[j]
	movq	(%r13,%r9,8), %xmm2

	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r9
	jmp	j_loop

.endj:
	# store y[i]
	movq	%xmm0, (%r14,%r8,8)

	incq	%r8
	jmp	i_loop

.done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
