	.file	"axpy.S"
	.globl	axpy
	.type	axpy, @function
	.text
	.p2align 4

axpy:
	# System V AMD64 ABI:
	#   rdi = n (long)
	#   rsi = a (double) -- actually in xmm0
	#   rdx = x (const double *)
	#   rcx = y (double *)
	#   xmm0 = a (double)
	
	# We need to compute y = a*x + y
	# Vectorize with SSE2
	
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
	dec	rax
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
