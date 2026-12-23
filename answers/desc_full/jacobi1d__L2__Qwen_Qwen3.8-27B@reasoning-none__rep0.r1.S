	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# rdi = tsteps
	# rsi = n
	# rdx = A (double*)
	# rcx = B (double*)
	
	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	pushq	%r9
	pushq	%r8
	leaq	-8(%rsp), %rsp
	
	# r12 = tsteps (loop counter)
	movq	%rdi, %r12
	# r13 = n
	movq	%rsi, %r13
	# r14 = A
	movq	%rdx, %r14
	# r15 = B
	movq	%rcx, %r15
	
	# Number of interior points: n-2
	# Interior indices: 1 to n-2, so count = n - 2
	# We'll loop over interior points
	
	# r8 = n - 2 (number of interior points)
	movq	%r13, %r8
	subq	$2, %r8
	
	# If r8 <= 0, just return (but n >= 3 so r8 >= 1)
	cmpq	$0, %r8
	jle	.Ldone
	
	# Load the magic number 1/3.0 into an XMM register
	# We'll compute (A[i-1] + A[i] + A[i+1]) / 3.0
	# = (A[i-1] + A[i] + A[i+1]) * (1.0/3.0)
	
	# Set up 1/3.0
	movsd	.Lc_one_third(%rip), %xmm6
	
.Ltsteps_loop:
	# For each timestep, we do:
	# 1. For i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
	# 2. For i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
	
	# --- Phase 1: Compute B from A ---
	# We need to iterate i from 1 to n-2
	# For each i, load A[i-1], A[i], A[i+1], sum them, multiply by 1/3, store to B[i]
	
	# Use a counter for the interior index
	movq	$1, %r9  # current interior index i
	movq	%r8, %r10  # number of interior points to process
	
.Lphase1_loop:
	# Load A[i-1], A[i], A[i+1]
	# A base is r14, element size 8 bytes
	# A[i-1] = A + (i-1)*8
	# A[i] = A + i*8
	# A[i+1] = A + (i+1)*8
	
	movq	%r9, %rax
	subq	$1, %rax
	leaq	(,%rax,8), %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm0   # A[i-1]
	
	movq	%r9, %rax
	leaq	(,%rax,8), %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm1   # A[i]
	
	movq	%r9, %rax
	addq	$1, %rax
	leaq	(,%rax,8), %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm2   # A[i+1]
	
	# Sum: xmm0 + xmm1 + xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	
	# Multiply by 1/3
	mulsd	%xmm6, %xmm0
	
	# Store to B[i]
	movq	%r9, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movsd	%xmm0, (%rax)
	
	# Next i
	incl	%r9
	decl	%r10
	jne	.Lphase1_loop
	
	# --- Phase 2: Compute A from B ---
	# Same but with B as source, A as destination
	movq	$1, %r9
	movq	%r8, %r10
	
.Lphase2_loop:
	# Load B[i-1], B[i], B[i+1]
	movq	%r9, %rax
	subq	$1, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movsd	(%rax), %xmm0   # B[i-1]
	
	movq	%r9, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movsd	(%rax), %xmm1   # B[i]
	
	movq	%r9, %rax
	addq	$1, %rax
	leaq	(,%rax,8), %rax
	addq	%r15, %rax
	movsd	(%rax), %xmm2   # B[i+1]
	
	# Sum
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	
	# Multiply by 1/3
	mulsd	%xmm6, %xmm0
	
	# Store to A[i]
	movq	%r9, %rax
	leaq	(,%rax,8), %rax
	addq	%r14, %rax
	movsd	%xmm0, (%rax)
	
	# Next i
	incl	%r9
	decl	%r10
	jne	.Lphase2_loop
	
	# Decrement tsteps
	decq	%r12
	jg	.Ltsteps_loop
	
.Ldone:
	# Restore stack
	leaq	8(%rsp), %rsp
	popl	%r8
	popl	%r9
	popl	%rbx
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbp
	ret

	.align 8
.Lc_one_third:
	.quad	0x3FC5555555555555  # 1.0/3.0

	.size	jacobi1d, .-jacobi1d
