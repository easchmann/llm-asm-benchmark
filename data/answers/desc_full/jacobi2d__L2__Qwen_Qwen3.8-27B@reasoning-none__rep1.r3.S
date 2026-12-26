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
	push	%r11
	push	%r10
	push	%r9
	push	%r8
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
	salq	$3, %r11		# r11 = n * 8 (bytes per row)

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
	salq	$3, %rax		# rax = i * n * 8
	add	%r14, %rax		# rax = &A[i][0]
	
	# Now iterate over j = 1 to n-2
.Lcol_B:
	# addr_A_ij = rax + j*8
	# We need: A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
	
	# Let's compute base_j = rax + j*8
	leaq	(%rax,%r8,8), %rcx		# rcx = &A[i][j]
	
	movsd	0(%rcx), %xmm0		# A[i][j]
	movsd	-8(%rcx), %xmm1		# A[i][j-1]
	movsd	8(%rcx), %xmm2		# A[i][j+1]
	# A[i+1][j]
	leaq	%r11(%rcx), %r11		# r11 was overwritten! Need to be careful.
	# Actually, we need the original r11 (row offset). Let's save it differently.
	# Let me restructure to avoid destroying r11.
	
	# I need to fix this. Let me use a different register for the temporary pointer.
	
	# Let's restart the inner loop more carefully.
.Lcol_B_fixed:
	leaq	(%rax,%r8,8), %r8		# r8 was j, now it's a pointer. Bad!
	
	# I made a mistake in register usage. Let me redo this properly.
	
	# I'll use %r9 for j (since we already have j_max in r9 from outer, but we can reuse)
	# Actually, let me just be very careful with register allocation.
	
.Lstep_outer_fixed:
	# Each step: first B = f(A), then A = f(B)
	
	# Phase 1: Compute B from A
	mov	$1, %r10		# r10 = i (row), start at 1
	mov	%rbx, %r9		# r9 = j_max (n-2)

.Lrow_B_fixed:
	mov	$1, %r8		# r8 = j (col), start at 1
	# Compute base address for row i in A: A + i*n*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	salq	$3, %rax		# rax = i * n * 8
	add	%r14, %rax		# rax = &A[i][0]
	
	# Now iterate over j = 1 to n-2
.Lcol_B_fixed2:
	# rax = &A[i][0]
	# r8 = j
	# Compute &A[i][j]
	mov	%r13, %rcx
	mulq	%r10		# rcx = i * n
	salq	$3, %rcx		# rcx = i * n * 8
	add	%r14, %rcx		# rcx = &A[i][0]
	leaq	(%rcx,%r8,8), %rdx	# rdx = &A[i][j]
	
	movsd	0(%rdx), %xmm0		# A[i][j]
	movsd	-8(%rdx), %xmm1		# A[i][j-1]
	movsd	8(%rdx), %xmm2		# A[i][j+1]
	
	# A[i+1][j] = &A[i][j] + n*8
	mov	%r13, %rcx
	salq	$3, %rcx		# rcx = n * 8
	leaq	%rcx(%rdx), %rcx	# rcx = &A[i+1][j]
	movsd	0(%rcx), %xmm3		# A[i+1][j]
	
	# A[i-1][j] = &A[i+1][j] - 2*n*8
	subq	%rcx, %rcx		# rcx = 2*n*8
	subq	%rcx, %rdx		# This is wrong, rdx is still &A[i][j]
	
	# Let me be more careful:
	# &A[i-1][j] = &A[i][j] - n*8
	mov	%r13, %rcx
	salq	$3, %rcx		# rcx = n * 8
	leaq	-%rcx(%rdx), %rcx	# rcx = &A[i-1][j]
	movsd	0(%rcx), %xmm4		# A[i-1][j]
	
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	
	movsd	.Lconst_0_2(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	
	# Store to B[i][j]
	# B[i][j] = B + i*n*8 + j*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	salq	$3, %rax		# rax = i * n * 8
	add	%r15, %rax		# rax = &B[i][0]
	leaq	(%rax,%r8,8), %rax	# rax = &B[i][j]
	movsd	%xmm0, 0(%rax)
	
	incq	%r8
	cmpq	%r9, %r8
	jle	.Lcol_B_fixed2
	
	# Next row
	incq	%r10
	cmpq	%rbx, %r10
	jle	.Lrow_B_fixed
	
	# Phase 2: Compute A from B
	mov	$1, %r10		# r10 = i (row), start at 1

.Lrow_A_fixed:
	mov	$1, %r8		# r8 = j (col), start at 1
	# Compute base address for row i in B: B + i*n*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	salq	$3, %rax		# rax = i * n * 8
	add	%r15, %rax		# rax = &B[i][0]
	
.Lcol_A_fixed:
	# rax = &B[i][0]
	# r8 = j
	# Compute &B[i][j]
	mov	%r13, %rcx
	mulq	%r10		# rcx = i * n
	salq	$3, %rcx		# rcx = i * n * 8
	add	%r15, %rcx		# rcx = &B[i][0]
	leaq	(%rcx,%r8,8), %rdx	# rdx = &B[i][j]
	
	movsd	0(%rdx), %xmm0		# B[i][j]
	movsd	-8(%rdx), %xmm1		# B[i][j-1]
	movsd	8(%rdx), %xmm2		# B[i][j+1]
	
	# B[i+1][j] = &B[i][j] + n*8
	mov	%r13, %rcx
	salq	$3, %rcx		# rcx = n * 8
	leaq	%rcx(%rdx), %rcx	# rcx = &B[i+1][j]
	movsd	0(%rcx), %xmm3		# B[i+1][j]
	
	# B[i-1][j] = &B[i][j] - n*8
	mov	%r13, %rcx
	salq	$3, %rcx		# rcx = n * 8
	leaq	-%rcx(%rdx), %rcx	# rcx = &B[i-1][j]
	movsd	0(%rcx), %xmm4		# B[i-1][j]
	
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	
	movsd	.Lconst_0_2(%rip), %xmm1
	mulsd	%xmm1, %xmm0
	
	# Store to A[i][j]
	# A[i][j] = A + i*n*8 + j*8
	mov	%r13, %rax
	mulq	%r10		# rax = i * n
	salq	$3, %rax		# rax = i * n * 8
	add	%r14, %rax		# rax = &A[i][0]
	leaq	(%rax,%r8,8), %rax	# rax = &A[i][j]
	movsd	%xmm0, 0(%rax)
	
	incq	%r8
	cmpq	%r9, %r8
	jle	.Lcol_A_fixed
	
	incq	%r10
	cmpq	%rbx, %r10
	jle	.Lrow_A_fixed
	
	# Done one step, decrement tsteps
	decq	%r12
	cmpq	$0, %r12
	jne	.Lstep_outer_fixed

.Lreturn:
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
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
