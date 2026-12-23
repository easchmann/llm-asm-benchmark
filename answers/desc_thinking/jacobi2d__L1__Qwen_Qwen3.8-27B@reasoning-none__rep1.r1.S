	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.align	16

	# void jacobi2d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

jacobi2d:
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	movsd	.LLC_0, %xmm0	# 0.2

	# tsteps outer loop
.L2:
	dec	%r12
	jle	.L19

	# n_minus_2 = n - 2
	sub	$2, %r13		# temporarily use r13 for n-2, but we need n later
	# Let me restructure: keep n in a separate register
	add	$2, %r13		# restore n
	mov	%r13, %r8		# r8 = n-2 (upper bound for i and j, inclusive)
	sub	$2, %r8

	# ---- First half: compute B from A ----
	mov	$1, %r9		# i = 1

.L4:
	# Check if i > n-2
	cmp	%r8, %r9
	jg	.L8

	# A row i base: A + i*n
	mov	%r13, %rax
	imul	%r9, %rax
	shl	$3, %rax
	add	%r14, %rax		# rax = &A[i][0]

	# B row i base: B + i*n
	mov	%r13, %rbx
	imul	%r9, %rbx
	shl	$3, %rbx
	add	%r15, %rbx		# rbx = &B[i][0]

	mov	$1, %r10		# j = 1
	jmp	.L6

.L6:
	cmp	%r8, %r10
	jg	.L8

	# Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
	# A[i][j]
	leaq	(%rax,%r10,8), %rax
	movsd	(%rax), %xmm1

	# A[i][j-1]
	leaq	-8(%rax), %rax
	addsd	(%rax), %xmm1

	# A[i][j+1]
	leaq	16(%rax), %rax
	addsd	(%rax), %xmm1

	# Restore rax to A[i][j]
	sub	$8, %rax		# rax = &A[i][j] again? No, let me reload

	# Actually, let me use a cleaner approach with explicit addresses
	# Reload A row i base
	mov	%r13, %rax
	imul	%r9, %rax
	shl	$3, %rax
	add	%r14, %rax		# rax = &A[i][0]

	# B row i base
	mov	%r13, %rbx
	imul	%r9, %rbx
	shl	$3, %rbx
	add	%r15, %rbx		# rbx = &B[i][0]

	# A[i][j]
	leaq	(%rax,%r10,8), %rax
	movsd	(%rax), %xmm1

	# A[i][j-1]
	leaq	-8(%rax), %rax
	addsd	(%rax), %xmm1

	# A[i][j+1]
	leaq	8(%rax), %rax
	addsd	(%rax), %xmm1

	# A[i+1][j]
	mov	%r13, %rax
	leaq	1(%r9), %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax
	leaq	(%rax,%r10,8), %rax
	addsd	(%rax), %xmm1

	# A[i-1][j]
	mov	%r13, %rax
	leaq	-1(%r9), %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax
	leaq	(%rax,%r10,8), %rax
	addsd	(%rax), %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to B[i][j]
	mov	%r13, %rax
	imul	%r9, %rax
	shl	$3, %rax
	add	%r15, %rax
	leaq	(%rax,%r10,8), %rax
	movsd	%xmm1, (%rax)

	# Next j
	inc	%r10
	jmp	.L6

.L8:
	# i++
	inc	%r9
	cmp	%r8, %r9
	jle	.L4

	# ---- Second half: compute A from B ----
	mov	$1, %r9		# i = 1

.L10:
	cmp	%r8, %r9
	jg	.L14

	# B row i base
	mov	%r13, %rax
	imul	%r9, %rax
	shl	$3, %rax
	add	%r15, %rax		# rax = &B[i][0]

	# A row i base
	mov	%r13, %rbx
	imul	%r9, %rbx
	shl	$3, %rbx
	add	%r14, %rbx		# rbx = &A[i][0]

	mov	$1, %r10		# j = 1
	jmp	.L12

.L12:
	cmp	%r8, %r10
	jg	.L14

	# Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
	# B[i][j]
	leaq	(%rax,%r10,8), %rax
	movsd	(%rax), %xmm1

	# B[i][j-1]
	leaq	-8(%rax), %rax
	addsd	(%rax), %xmm1

	# B[i][j+1]
	leaq	8(%rax), %rax
	addsd	(%rax), %xmm1

	# B[i+1][j]
	mov	%r13, %rax
	leaq	1(%r9), %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax
	leaq	(%rax,%r10,8), %rax
	addsd	(%rax), %xmm1

	# B[i-1][j]
	mov	%r13, %rax
	leaq	-1(%r9), %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax
	leaq	(%rax,%r10,8), %rax
	addsd	(%rax), %xmm1

	# Multiply by 0.2
	mulsd	%xmm0, %xmm1

	# Store to A[i][j]
	mov	%r13, %rax
	imul	%r9, %rax
	shl	$3, %rax
	add	%r14, %rax
	leaq	(%rax,%r10,8), %rax
	movsd	%xmm1, (%rax)

	# Next j
	inc	%r10
	jmp	.L12

.L14:
	inc	%r9
	cmp	%r8, %r9
	jle	.L10

	# End of one tstep
	jmp	.L2

.L19:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret

	.align 4
.LLC_0:
	.long	0
	.long	0x4059999a	# 0.2 in double precision

	.size	jacobi2d, .-jacobi2d
