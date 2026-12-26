	.file	"jacobi1d.s"
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# void jacobi1d(long tsteps, long n, double *A, double *B)
	# System V: rdi = tsteps, rsi = n, rdx = A, rcx = B
	#
	# We need to:
	#   for t in [0, tsteps):
	#       for i in [1, n-1): B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
	#       for i in [1, n-1): A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
	#
	# Elements 0 and n-1 of both arrays are fixed boundaries (never written).
	# n >= 3, tsteps >= 1.

	# Save callee-saved registers we'll use
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Set up local variables
	mov	%rdi, %r14		# r14 = tsteps (outer loop counter)
	mov	%rsi, %r13		# r13 = n
	lea	%rdx, %r12		# r12 = pointer to A (but A is in rdx, we keep rdx as base A)
	# Actually: rdx = A, rcx = B. Let's keep them as base pointers.
	# We'll use:
	#   r12 = A base
	#   r13 = n
	#   r14 = tsteps remaining
	#   rbx = current A index pointer helper
	#
	# Let me reorganize:
	#   %r12 = A (base pointer)
	#   %rcx = B (base pointer)
	#   %r13 = n
	#   %r14 = tsteps
	mov	%rdx, %r12		# r12 = A
	# rcx already = B

	# If tsteps <= 0, return immediately (though problem says tsteps >= 1)
	cmp	$0, %r14
	jle	.Lend

	# n must be at least 3. The interior range is i = 1 to n-2 inclusive.
	# Number of interior elements = n - 2
	# We'll loop over interior elements.

	# Precompute the reciprocal of 3.0
	movsd	.Ldivisor3(%rip), %xmm1		# 1.0/3.0

.Louter:
	# --- First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 for i = 1..n-2 ---
	# i ranges from 1 to n-2 (inclusive), so count = n - 2

	# Compute start and end
	# A[i-1] for i=1 is A[0]. A[i+1] for i=n-2 is A[n-1].
	# Let's iterate with a counter.

	mov	%r13, %rbx
	dec	%rbx				# rbx = n-1
	dec	%rbx				# rbx = n-2  (last interior index)

	mov	$1, %r15			# r15 = current i
	cmp	%r15, %rbx
	jle	.Lsweep1_done

	mov	%r12, %rax		# rax = A base
	mov	%rcx, %rdi		# rdi = B base

.Lsweep1:
	# i is in %r15
	# A[i-1] is at A + (i-1)*8
	# A[i]   is at A + i*8
	# A[i+1] is at A + (i+1)*8
	#
	# rax points to A base. Let's compute pointers.
	# A[i-1]: rax + (%r15 - 1) * 8
	# A[i]:   rax + %r15 * 8
	# A[i+1]: rax + (%r15 + 1) * 8

	# Compute A[i]
	mov	%r15, %r8
	shl	$3, %r8
	add	%rax, %r8		# r8 = &A[i]

	# A[i-1]
	sub	$8, %r8		# r8 = &A[i-1]
	movsd	(%r8), %xmm0		# xmm0 = A[i-1]

	# A[i]
	add	$8, %r8		# r8 = &A[i]
	movsd	(%r8), %xmm2		# xmm2 = A[i]
	addsd	%xmm0, %xmm2		# xmm2 = A[i-1] + A[i]

	# A[i+1]
	add	$8, %r8		# r8 = &A[i+1]
	movsd	(%r8), %xmm0		# xmm0 = A[i+1]
	addsd	%xmm0, %xmm2		# xmm2 = A[i-1] + A[i] + A[i+1]

	# Divide by 3: multiply by 1/3
	mulsd	%xmm1, %xmm2		# xmm2 = (A[i-1]+A[i]+A[i+1]) / 3.0

	# Store to B[i]
	mov	%r15, %r8
	shl	$3, %r8
	add	%rdi, %r8		# r8 = &B[i]
	movsd	%xmm2, (%r8)

	inc	%r15
	cmp	%r15, %rbx
	jl	.Lsweep1

.Lsweep1_done:

	# --- Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 for i = 1..n-2 ---
	# Now read from B, write to A.

	mov	%r13, %rbx
	dec	%rbx				# n-1
	dec	%rbx				# n-2

	mov	$1, %r15
	cmp	%r15, %rbx
	jle	.Lsweep2_done

	mov	%rcx, %rax		# rax = B base (source)
	mov	%r12, %rdi		# rdi = A base (destination)

.Lsweep2:
	# i is in %r15
	# B[i-1], B[i], B[i+1] -> A[i]

	mov	%r15, %r8
	shl	$3, %r8
	add	%rax, %r8		# r8 = &B[i]

	# B[i-1]
	sub	$8, %r8
	movsd	(%r8), %xmm0		# B[i-1]

	# B[i]
	add	$8, %r8
	movsd	(%r8), %xmm2		# B[i]
	addsd	%xmm0, %xmm2		# B[i-1] + B[i]

	# B[i+1]
	add	$8, %r8
	movsd	(%r8), %xmm0		# B[i+1]
	addsd	%xmm0, %xmm2		# B[i-1] + B[i] + B[i+1]

	mulsd	%xmm1, %xmm2		# / 3.0

	# Store to A[i]
	mov	%r15, %r8
	shl	$3, %r8
	add	%rdi, %r8		# &A[i]
	movsd	%xmm2, (%r8)

	inc	%r15
	cmp	%r15, %rbx
	jl	.Lsweep2

.Lsweep2_done:

	dec	%r14
	jg	.Louter

.Lend:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section	.rodata
.Ldivisor3:
	# 1.0/3.0 in double precision
	# 0x3FD5555555555555
	.quad	0x3FD5555555555555
	.size	jacobi1d, .-jacobi1d
