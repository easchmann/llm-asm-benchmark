	.file	"jacobi2d.S"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

jacobi2d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp

	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
	mov	%rdi, %r12		# r12 = tsteps
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A base
	mov	%rcx, %r15		# r15 = B base

	# Early exit if tsteps == 0 or n < 3
	cmp	$0, %r12
	je	.Lreturn
	cmp	$3, %r13
	jb	.Lreturn

	# n_inner = n - 2 (number of interior points per row/col)
	leaq	-2(%r13), %rbx	# rbx = n - 2

	# Precompute byte offset for one row: n * 8
	mov	%r13, %r11
	sall	$3, %r11		# r11 = n * 8 (bytes per row)

.Lstep_outer:
	# Each step: first B = f(A), then A = f(B)
	
	# Phase 1: Compute B from A
	mov	$1, %r10		# r10 = i (row), start at 1
	mov	%rbx, %r9		# r9 = j_max (n-2)

.Lrow_B:
	mov	$1, %r8		# r8 = j (col), start at 1
	# Compute base address for row i in A: A + i*n*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	sall	$3, %rax		# rax = i * n * 8
	add	%r14, %rax		# rax = &A[i][0]
	
	# Now iterate over j = 1 to n-2
.Lcol_B:
	# addr_A_ij = rax + j*8
	# We need: A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
	
	# Compute addresses
	leaq	8(%rax,%r8,8), %rcx		# &A[i][j+1] -> rcx (temporary, will overwrite B pointer usage? No, we use r15 for B)
	# Let me use different temp regs. We have rax = &A[i][0]
	
	# Let me use:
	# rax = &A[i][0]
	# offset for j is j*8
	# A[i][j]   = rax + j*8
	# A[i][j-1] = rax + (j-1)*8 = rax + j*8 - 8
	# A[i][j+1] = rax + (j+1)*8 = rax + j*8 + 8
	# A[i+1][j] = rax + n*8 + j*8
	# A[i-1][j] = rax - n*8 + j*8
	
	# Let's compute base_j = rax + j*8
	leaq	(%rax,%r8,8), %rcx		# rcx = &A[i][j]
	
	movsd	0(%rcx), %xmm0		# A[i][j]
	movsd	-8(%rcx), %xmm1		# A[i][j-1]
	movsd	8(%rcx), %xmm2		# A[i][j+1]
	# A[i+1][j]
	addq	%r11, %rcx		# rcx = &A[i][j] + n*8 = &A[i+1][j]
	movsd	0(%rcx), %xmm3		# A[i+1][j]
	# A[i-1][j] = &A[i+1][j] - 2*n*8
	subq	%r11, %rcx
	subq	%r11, %rcx		# rcx = &A[i-1][j]
	movsd	0(%rcx), %xmm4		# A[i-1][j]
	
	# Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	
	# Multiply by 0.2
	movsd	.Lconst_0_2(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	
	# Store to B[i][j]
	# B[i][j] = B + i*n*8 + j*8
	# We had rax = &A[i][0], so &B[i][0] = r15 + (rax - r14)
	subq	%r14, %rax		# rax = i*n*8
	addq	%r15, %rax		# rax = &B[i][0]
	leaq	(%rax,%r8,8), %rax	# rax = &B[i][j]
	movsd	%xmm0, 0(%rax)
	
	incq	%r8
	cmpq	%r9, %r8
	jle	.Lcol_B
	
	# Next row
	incq	%r10
	cmpq	%rbx, %r10
	jle	.Lrow_B
	
	# Phase 2: Compute A from B
	mov	$1, %r10		# r10 = i (row), start at 1

.Lrow_A:
	mov	$1, %r8		# r8 = j (col), start at 1
	# Compute base address for row i in B: B + i*n*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	sall	$3, %rax		# rax = i * n * 8
	add	%r15, %rax		# rax = &B[i][0]
	
.Lcol_A:
	leaq	(%rax,%r8,8), %rcx		# rcx = &B[i][j]
	
	movsd	0(%rcx), %xmm0		# B[i][j]
	movsd	-8(%rcx), %xmm1		# B[i][j-1]
	movsd	8(%rcx), %xmm2		# B[i][j+1]
	addq	%r11, %rcx		# rcx = &B[i+1][j]
	movsd	0(%rcx), %xmm3		# B[i+1][j]
	subq	%r11, %rcx
	subq	%r11, %rcx		# rcx = &B[i-1][j]
	movsd	0(%rcx), %xmm4		# B[i-1][j]
	
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	
	movsd	.Lconst_0_2(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	
	# Store to A[i][j]
	subq	%r15, %rax		# rax = i*n*8
	addq	%r14, %rax		# rax = &A[i][0]
	leaq	(%rax,%r8,8), %rax	# rax = &A[i][j]
	movsd	%xmm0, 0(%rax)
	
	incq	%r8
	cmpq	%r9, %r8
	jle	.Lcol_A
	
	incq	%r10
	cmpq	%rbx, %r10
	jle	.Lrow_A
	
	# Done one step, decrement tsteps
	decq	%r12
	cmpq	$0, %r12
	jne	.Lstep_outer

.Lreturn:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.Lconst_0_2:
	.quad	0x3FCA666666666666	# double 0.2
	.text

	.ident	"GCC: (x86_64) 12.0.0"
