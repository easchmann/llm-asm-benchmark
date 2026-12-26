	.globl axpy
	.text
	.p2align 4

axpy:
	# System V ABI:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (const double *)
	# rdx = y (double *)
	#
	# We need to compute y[i] += a * x[i] for i in [0, n)
	#
	# Strategy:
	# 1. Save callee-saved registers (rbx, r12, r13, r14, r15)
	# 2. Use SSE2 to process 2 doubles at a time
	# 3. Handle remainder elements with scalar operations
	#
	# Callee-saved registers that we will use: rbx, r12, r13
	# We need to preserve: rbx, r12, r13, r14, r15
	
	pushq %rbx
	pushq %r12
	pushq %r13
	
	movq %rdi, %r12		# r12 = n
	movq %rsi, %r13		# r13 = x pointer
	movq %rdx, %rbx		# rbx = y pointer
	# a is in xmm0
	
	# We'll loop with SSE2 processing 2 doubles at a time
	# n is at least 1, so we don't need to handle n=0
	
	# Check if n >= 2 for the vectorized part
	cmpq $2, %r12
	jl  Lscalar_start
	
	# Vectorized loop: process 2 doubles at a time
Lvec_loop:
	# Load 2 doubles from x
	movapd (%r13), %xmm1
	# Multiply by a
	mulpd %xmm0, %xmm1
	# Load 2 doubles from y
	movapd (%rbx), %xmm2
	# Add: xmm1 += xmm2
	addpd %xmm2, %xmm1
	# Store back to y
	movapd %xmm1, (%rbx)
	
	# Advance pointers
	addq $16, %r13
	addq $16, %rbx
	subq $2, %r12
	
	# Check if we can do another vector iteration
	cmpq $2, %r12
	jge Lvec_loop
	
	# Now handle remaining elements (0 or 1)
	cmpq $1, %r12
	je Lscalar_one
	
	jmp Lcleanup

Lscalar_one:
	# Process one double
	movsd (%r13), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%rbx), %xmm1
	movsd %xmm1, (%rbx)
	jmp Lcleanup

Lscalar_start:
	# n was 1
	movsd (%r13), %xmm1
	mulsd %xmm0, %xmm1
	addsd (%rbx), %xmm1
	movsd %xmm1, (%rbx)

Lcleanup:
	# Restore callee-saved registers
	popq %r13
	popq %r12
	popq %rbx
	ret

	.section .note.GNU-stack,"",%progbits
