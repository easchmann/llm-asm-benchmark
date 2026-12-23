	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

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
	push	%r11
	push	%r10
	push	%r9
	mov	%rsp, %rbp

	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B

	movsd	.LLC_0, %xmm0	# 0.2

	# row_stride = n * 8
	mov	%r13, %r11
	shl	$3, %r11		# r11 = n * 8

	# i_max = n - 2
	mov	%r13, %r10
	sub	$2, %r10		# r10 = n - 2

	# tsteps outer loop
.L2:
	dec	%r12
	jle	.L19

	# ---- First half: compute B from A ----
	mov	$1, %r9		# i = 1
	jmp	.L4_chk

.L4:
	# rowA = A + i * n * 8
	# rowB = B + i * n * 8
	# rowA_prev = rowA - row_stride
	# rowA_next = rowA + row_stride

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax		# rax = &A[i][0]
	mov	%rax, %r8		# save rowA

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax		# rax = &B[i][0]
	mov	%rax, %r11		# save rowB (but r11 = row_stride, so use another reg)
	# Oops, r11 is row_stride. Let me use r10? No, r10 is i_max.
	# Let me reorganize registers.
	# r12 = tsteps
	# r13 = n
	# r14 = A
	# r15 = B
	# r11 = row_stride (n*8)
	# r10 = i_max (n-2)
	# r9 = i (loop var)
	# rbx = j (loop var)
	# rax, rcx, rdx, rsi = temp
	# r8 = temp

	# Let me use rdx for rowB_base
	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax		# rax = &B[i][0]
	mov	%rax, %rdx		# rdx = rowB_base

	mov	$1, %rbx		# j = 1
	jmp	.L6_chk

.L6:
	# j8 = j * 8
	mov	%rbx, %rax
	shl	$3, %rax		# rax = j * 8
	mov	%rax, %rcx		# rcx = j8

	# A[i][j] = *(rowA + j8)
	# A[i][j-1] = *(rowA + j8 - 8)
	# A[i][j+1] = *(rowA + j8 + 8)
	# A[i+1][j] = *(rowA + row_stride + j8)
	# A[i-1][j] = *(rowA - row_stride + j8)

	mov	%r8, %rax		# rax = rowA
	leaq	(%rax,%rcx), %rax
	movsd	(%rax), %xmm1

	leaq	-8(%rax), %rax
	addsd	(%rax), %xmm1

	leaq	16(%rax), %rax
	addsd	(%rax), %xmm1

	# A[i+1][j]
	mov	%r8, %rax
	leaq	(%rax,%r11), %rax
	leaq	(%rax,%rcx), %rax
	addsd	(%rax), %xmm1

	# A[i-1][j]
	mov	%r8, %rax
	leaq	-1(%rax,%r11), %rax
	leaq	(%rax,%rcx), %rax
	addsd	(%rax), %xmm1

	mulsd	%xmm0, %xmm1

	# Store to B[i][j]
	mov	%rdx, %rax
	leaq	(%rax,%rcx), %rax
	movsd	%xmm1, (%rax)

	inc	%rbx

.L6_chk:
	cmp	%r10, %rbx
	jg	.L8

	jmp	.L6

.L8:
	inc	%r9
	cmp	%r10, %r9
	jg	.L10

	jmp	.L4

.L4_chk:
	cmp	%r10, %r9
	jg	.L10

	jmp	.L4

	# ---- Second half: compute A from B ----
.L10:
	mov	$1, %r9		# i = 1
	jmp	.L12_chk

.L12:
	# rowB = B + i * n * 8
	# rowA = A + i * n * 8

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r15, %rax		# rax = &B[i][0]
	mov	%rax, %r8		# r8 = rowB_base

	mov	%r9, %rax
	imul	%r13, %rax
	shl	$3, %rax
	add	%r14, %rax		# rax = &A[i][0]
	mov	%rax, %rdx		# rdx = rowA_base

	mov	$1, %rbx		# j = 1
	jmp	.L14_chk

.L14:
	# j8 = j * 8
	mov	%rbx, %rax
	shl	$3, %rax
	mov	%rax, %rcx		# rcx = j8

	# B[i][j]
	mov	%r8, %rax
	leaq	(%rax,%rcx), %rax
	movsd	(%rax), %xmm1

	leaq	-8(%rax), %rax
	addsd	(%rax), %xmm1

	leaq	16(%rax), %rax
	addsd	(%rax), %xmm1

	# B[i+1][j]
	mov	%r8, %rax
	leaq	(%rax,%r11), %rax
	leaq	(%rax,%rcx), %rax
	addsd	(%rax), %xmm1

	# B[i-1][j]
	mov	%r8, %rax
	leaq	-1(%rax,%r11), %rax
	leaq	(%rax,%rcx), %rax
	addsd	(%rax), %xmm1

	mulsd	%xmm0, %xmm1

	# Store to A[i][j]
	mov	%rdx, %rax
	leaq	(%rax,%rcx), %rax
	movsd	%xmm1, (%rax)

	inc	%rbx

.L14_chk:
	cmp	%r10, %rbx
	jg	.L18

	jmp	.L14

.L18:
	inc	%r9
	cmp	%r10, %r9
	jg	.L19a

	jmp	.L12

.L12_chk:
	cmp	%r10, %r9
	jg	.L19a

	jmp	.L12

.L19a:
	jmp	.L2

.L19:
	pop	%r9
	pop	%r10
	pop	%r11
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
