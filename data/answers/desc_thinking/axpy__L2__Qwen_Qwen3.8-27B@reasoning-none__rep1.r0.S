	.file	"axpy.S"
	.globl	axpy
	.type	axpy, @function
	.text
	.p2align 4
	.p2align 3

axpy:
	# System V AMD64 ABI:
	#   rdi = n (long)
	#   rsi = a (double) -- actually in xmm0
	#   rdx = x (const double *)
	#   rcx = y (double *)
	#   xmm0 = a (double)
	
	# We need to compute y = a*x + y
	# Vectorize with SSE/AVX
	
	# Check if n is 0 (though problem says n >= 1)
	# n is in rdi
	
	# Handle small n cases with scalar code
	# We'll use a threshold: if n < 8, do scalar
	# Actually, let's do: if n <= 7, scalar; else vectorize with 4-element chunks (SSE) or 8-element (AVX)
	
	# For simplicity and good performance, use SSE2 with 4 doubles per iteration.
	# Actually, let's use AVX for 8 doubles if available. But to keep it simple and portable,
	# let's use SSE2 with 4 doubles per iteration.
	
	# Strategy:
	# 1. If n < 4, do scalar for all
	# 2. If n >= 4, process 4-element chunks with SSE, then handle remainder scalar
	
	# Let's use a cleaner approach:
	# - Compute number of 4-element chunks: n / 4
	# - Process those with SSE
	# - Process remaining n % 4 with scalar
	
	# Load scalar 'a' from xmm0 into xmm1 for use as broadcast
	# Actually, we can just use it directly.
	
	# Save a in xmm1
	movsd	xmm1, xmm0
	
	# n is in rdi
	test	rdi, rdi
	jz	.Ldone
	
	# If n < 4, do scalar only
	cmp	rdi, 4
	jb	.Lscalar_all
	
	# We have at least 4 elements
	# Compute number of 4-element groups
	mov	rax, rdi
	shr	rax, 2		# rax = n / 4 (integer division)
	# rdx = x, rcx = y, xmm1 = a
	# rax = number of 4-element chunks
	jz	.Lscalar_rest	# if 0 chunks (n < 4), but we checked n >= 4, so this won't happen
	
.Lvec_loop:
	# Load 4 doubles from x
	movupd	xmm2, (rdx)
	# Load 4 doubles from y
	movupd	xmm3, (rcx)
	# Multiply x by a
	mulpd	xmm2, xmm1
	# Add
	addpd	xmm2, xmm3
	# Store to y
	movupd	(rcx), xmm2
	# Advance pointers
	add	rax, -1
	add	rdx, 32
	add	rcx, 32
	jnz	.Lvec_loop
	
	# Now handle remainder: n % 4 elements
.Lscalar_rest:
	# Remainder count
	mov	rax, rdi
	and	rax, 3		# rax = n % 4
	jz	.Ldone_scalar
	
.Lscalar_loop:
	# Load x[i]
	movsd	xmm2, (rdx)
	# Multiply by a
	mulpd	xmm2, xmm1
	# Load y[i]
	movsd	xmm3, (rcx)
	# Add
	addsd	xmm2, xmm3
	# Store to y
	movsd	(rcx), xmm2
	# Advance
	add	rdx, 8
	add	rcx, 8
	dec	rax
	jnz	.Lscalar_loop
	
.Ldone_scalar:
	# Restore xmm0? No need, it's caller-saved in System V for callee.
	# Actually, xmm0 is the return value register, but this function returns void.
	# In System V, xmm0-xmm7 are caller-saved, so we don't need to preserve them.
	jmp	.Ldone

.Lscalar_all:
	# All scalar: process n elements one by one
.Lscalar_all_loop:
	movsd	xmm2, (rdx)
	mulpd	xmm2, xmm1
	movsd	xmm3, (rcx)
	addsd	xmm2, xmm3
	movsd	(rcx), xmm2
	add	rdx, 8
	add	rcx, 8
	dec	rdi
	jnz	.Lscalar_all_loop

.Ldone:
	ret

	.size	axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
