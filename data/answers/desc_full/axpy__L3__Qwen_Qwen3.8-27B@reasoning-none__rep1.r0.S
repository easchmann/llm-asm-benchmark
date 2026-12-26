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
	# 1. Load 'a' into a register (xmm0 has it already, but we need to keep it)
	# 2. Use SSE2 to process 2 doubles at a time
	# 3. Handle remainder elements with scalar operations
	
	movq %rdi, %rcx		# save n in rcx
	movq %rsi, %rax		# x pointer in rax
	movq %rdx, %rbx		# y pointer in rbx
	
	# a is in xmm0, we'll use it throughout
	# Let's save a in another register for safety? Actually xmm0 is fine, but
	# we need to be careful. Let's use xmm1 for the scaled x values.
	
	# We'll loop with SSE2 processing 2 doubles at a time
	# n is at least 1, so we don't need to handle n=0
	
	# Check if n >= 2 for the vectorized part
	cmpq $2, %rcx
	jl  Lscalar_start
	
	# Vectorized loop: process 2 doubles at a time
	movdqa %xmm0, %xmm1	# copy a to xmm1
	# We need to process in chunks of 2
	# Use a loop that processes 2 doubles per iteration
	
Lvec_loop:
	# Load 2 doubles from x
	movapd (%rax), %xmm2
	# Multiply by a
	mulpd %xmm0, %xmm2
	# Load 2 doubles from y
	addpd (%rbx), %xmm2
	# Store back to y
	movapd %xmm2, (%rbx)
	
	# Advance pointers
	addq $16, %rax
	addq $16, %rbx
	subq $2, %rcx
	
	# Check if we can do another vector iteration
	cmpq $2, %rcx
	jge Lvec_loop
	
	# Now handle remaining elements (0, 1, or ... well, since we subtracted 2 each time,
	# and we entered with rcx >= 2, after the loop rcx is 0 or 1)
	# Actually, since we only enter the vector loop when rcx >= 2, and we subtract 2,
	# after the loop rcx is either 0 or 1.
	
	# If rcx == 1, we need to process one more element
	cmpq $1, %rcx
	je Lscalar_one
	
	jmp Ldone

Lscalar_one:
	# Process one double
	movsd (%rax), %xmm2
	mulsd %xmm0, %xmm2
	addsd (%rbx), %xmm2
	movsd %xmm2, (%rbx)
	jmp Ldone

Lscalar_start:
	# n was 1 (since n >= 1 and we didn't enter vector loop)
	# Actually n could be 1 only (since n >= 1 and n < 2 means n == 1)
	movsd (%rax), %xmm2
	mulsd %xmm0, %xmm2
	addsd (%rbx), %xmm2
	movsd %xmm2, (%rbx)

Ldone:
	ret

	.section .note.GNU-stack,"",%progbits
