	.text
	.globl trmv
	.type trmv, @function

trmv:
	# System V x86-64 calling convention:
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# r14 = n
	# r15 = L pointer
	# rbx = x pointer
	# r12 = y pointer
	movq %rdi, %r14
	movq %rsi, %r15
	movq %rdx, %rbx
	movq %rcx, %r12

	# Outer loop: i from n-1 down to 0
	movq %r14, %r13      # r13 = i
	decq %r13
	jl .Ldone

.Louter:
	# For each i, compute y[i] = sum_{j=0..i} L[i*n+j] * x[j]
	# Initialize accumulator
	pxor %xmm0, %xmm0    # xmm0 = 0.0

	# Inner loop: j from 0 to i
	movq %r13, %rax      # rax = j
	decq %rax
	jl .Lstore_y

.Linner:
	# index = i * n + j = r13 * r14 + rax
	# L address = r15 + index * 8
	# x address = rbx + rax * 8

	# Compute row offset: i * n * 8 = i * (n * 8)
	# We can compute i * n first, then add j
	movq %r13, %rax
	imulq %r14, %rax     # rax = i * n

	# Load L[i*n + j]
	movapd (%r15, %rax, 8), %xmm1

	# Load x[j]
	movapd (%rbx, %rax, 8), %xmm2

	# Multiply and add
	mulpd %xmm2, %xmm1
	addpd %xmm1, %xmm0

	# Increment j
	incq %rax
	cmpq %r13, %rax
	jle .Linner

.Lstore_y:
	# Store y[i]
	movapd %xmm0, (%r12, %r13, 8)

	# Decrement i
	decq %r13
	jge .Louter

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size trmv, .-trmv
