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
	push rbx
	push r12
	push r13
	push r14
	push r15

	# r14 = n
	# r15 = L pointer
	# rbx = x pointer
	# r12 = y pointer
	movq r14, rdi
	movq r15, rsi
	movq rbx, rdx
	movq r12, rcx

	# Outer loop: i from n-1 down to 0
	movq r13, r14      # r13 = i
	decq r13
	jl .Ldone

.Louter:
	# For each i, compute y[i] = sum_{j=0..i} L[i*n+j] * x[j]
	# Initialize accumulator
	pxorq xmm0, xmm0       # xmm0 = 0.0

	# Inner loop: j from 0 to i
	movq rax, r13          # rax = j
	decq rax
	jl .Lstore_y

.Linner:
	# index = i * n + j = r13 * r14 + rax
	# L address = r15 + index * 8
	# x address = rbx + rax * 8

	# Compute row offset: i * n * 8 = i * (n * 8)
	# We can compute i * n first, then add j
	movq rax, r13
	imulq rax, r14         # rax = i * n

	# Load L[i*n + j]
	movapd xmm1, [r15 + rax*8]

	# Load x[j]
	movapd xmm2, [rbx + rax*8]

	# Multiply and add
	mulpd xmm1, xmm2
	addpd xmm0, xmm1

	# Increment j
	incq rax
	cmpq rax, r13
	jle .Linner

.Lstore_y:
	# Store y[i]
	movapd [r12 + r13*8], xmm0

	# Decrement i
	decq r13
	jge .Louter

.Ldone:
	# Restore callee-saved registers
	popq r15
	popq r14
	popq r13
	popq r12
	popq rbx
	ret

	.size trmv, .-trmv
