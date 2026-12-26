	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.align	16

jacobi2d:
	# System V x86-64 calling convention:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rbp, %rsp
	# We'll use:
	# %r12 = n
	# %r13 = n (as double count for loops)
	# %r14 = A pointer
	# %r15 = B pointer
	mov	%rsi, %r12
	mov	%rdx, %r14
	mov	%rcx, %r15

	# Preload constant 0.2 into XMM0
	movsd	.LLC_0, %xmm0

	# tsteps loop
	jmp	.L2

.L2:
	# Decrement tsteps
	sub	$1, %rdi
	je	.L19

	# ---- First half: compute B from A for interior points ----
	# i from 1 to n-2
	mov	%r12, %r8
	sub	$2, %r8		# r8 = n-2, upper bound for i (inclusive)
	mov	$1, %r9		# i = 1

.L4:
	# For each row i, process all interior columns j from 1 to n-2
	# Base address for A row i: A + i*n
	mov	%r12, %rax
	mul	%r9, %rax		# rax = i * n
	add	%r14, %rax		# rax = &A[i][0]
	# Base address for B row i: B + i*n
	mov	%r12, %rbx
	mul	%r9, %rbx		# rbx = i * n
	add	%r15, %rbx		# rbx = &B[i][0]

	# j from 1 to n-2
	mov	$1, %r10		# j = 1
	jmp	.L6

.L6:
	# Check if j > n-2
	cmp	%r8, %r10
	jg	.L8

	# Compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
	# Current A[i][j]: rax + j*8
	mov	%r10, %rax
	shl	$3, %rax
	add	%r14, %rax		# will fix: we need &A[i][j]
	# Actually let me redo: we have row base in %r14 for A, but we computed it above.
	# Let me restructure: keep A_row_base and B_row_base in registers.
	# I'll reload.

	# A[i][j]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	shl	$3, %rax
	add	%r14, %rax
	movsd	(%%rax), %xmm1		# A[i][j]

	# A[i][j-1]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r14, %rax
	addsd	(%%rax), %xmm1		# + A[i][j-1]

	# A[i][j+1]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r14, %rax
	addsd	(%%rax), %xmm1		# + A[i][j+1]

	# A[i+1][j]
	mov	%r12, %rax
	mov	%r9, %rbx
	add	$1, %rbx
	mul	%r12, %rbx
	add	%r10, %rbx
	shl	$3, %rbx
	add	%r14, %rbx
	addsd	(%%rbx), %xmm1		# + A[i+1][j]

	# A[i-1][j]
	mov	%r12, %rax
	mov	%r9, %rbx
	sub	$1, %rbx
	mul	%r12, %rbx
	add	%r10, %rbx
	shl	$3, %rbx
	add	%r14, %rbx
	addsd	(%%rbx), %xmm1		# + A[i-1][j]

	# Multiply by 0.2
	mulsd	.LLC_0, %xmm1

	# Store to B[i][j]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	%xmm1, (%%rax)

	# Next j
	inc	%r10
	jmp	.L6

.L8:
	# i++
	inc	%r9
	cmp	%r8, %r9
	jle	.L4

	# ---- Second half: compute A from B for interior points ----
	# i from 1 to n-2
	mov	$1, %r9

.L10:
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r15, %rax		# B row base
	mov	%r12, %rbx
	mul	%r9, %rbx
	add	%r14, %rbx		# A row base

	mov	$1, %r10
	jmp	.L12

.L12:
	cmp	%r8, %r10
	jg	.L14

	# Compute A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
	# B[i][j]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	shl	$3, %rax
	add	%r15, %rax
	movsd	(%%rax), %xmm1

	# B[i][j-1]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	sub	$1, %rax
	shl	$3, %rax
	add	%r15, %rax
	addsd	(%%rax), %xmm1

	# B[i][j+1]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	add	$1, %rax
	shl	$3, %rax
	add	%r15, %rax
	addsd	(%%rax), %xmm1

	# B[i+1][j]
	mov	%r12, %rax
	mov	%r9, %rbx
	add	$1, %rbx
	mul	%r12, %rbx
	add	%r10, %rbx
	shl	$3, %rbx
	add	%r15, %rbx
	addsd	(%%rbx), %xmm1

	# B[i-1][j]
	mov	%r12, %rax
	mov	%r9, %rbx
	sub	$1, %rbx
	mul	%r12, %rbx
	add	%r10, %rbx
	shl	$3, %rbx
	add	%r15, %rbx
	addsd	(%%rbx), %xmm1

	mulsd	.LLC_0, %xmm1

	# Store to A[i][j]
	mov	%r12, %rax
	mul	%r9, %rax
	add	%r10, %rax
	shl	$3, %rax
	add	%r14, %rax
	movsd	%xmm1, (%%rax)

	inc	%r10
	jmp	.L12

.L14:
	inc	%r9
	cmp	%r8, %r9
	jle	.L10

	# End of one tstep, loop back
	jmp	.L2

.L19:
	# Done all tsteps
	leave
	ret

	.align 4
.LLC_0:
	.long	0			# lower 32 bits of 0.2
	.long	0x4059999a		# upper 32 bits (0.2 in double precision)

	.size	jacobi2d, .-jacobi2d
