	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
	#
	# We'll implement a double-buffered Jacobi iteration:
	# For each timestep:
	#   Pass 1: compute B from A (interior only)
	#   Pass 2: compute A from B (interior only)
	#
	# The formula for each interior point (i,j,k):
	#   new = old + 0.125*(diff_i + diff_j + diff_k)
	#   where diff_i = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
	#   etc.
	#
	# Index: (i*n + j)*n + k = i*n^2 + j*n + k

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r12 # we'll use r12 for n, r13 for n2, r14 for A, r15 for B
	movq	%rsi, %r12	# n
	movq	%rdx, %r14	# A
	movq	%rcx, %r15	# B

	# n2 = n * n
	movq	%r12, %rax
	imulq	%r12, %rax	# %rax = n*n

	# Load constant 0.125
	# We'll precompute -0.25 and 0.125 as doubles in memory or use immediate
	# Actually, let's think about the formula more carefully:
	# new = A[i][j][k] + 0.125 * (sum of 6 neighbors - 6*A[i][j][k])
	#     = A[i][j][k] - 0.75*A[i][j][k] + 0.125 * sum(6 neighbors)
	#     = 0.25 * A[i][j][k] + 0.125 * (A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1])
	#
	# So: new = 0.25 * center + 0.125 * (sum of 6 neighbors)

	# Timestep loop
	movq	%rdi, %r13	# r13 = tsteps counter

.Ltstep:
	# --- Pass 1: B = f(A) for interior points ---
	# i from 1 to n-2
	# j from 1 to n-2
	# k from 1 to n-2

	movq	%r12, %rax
	decq	%rax	# rax = n-2 (last valid interior index)

	movq	$1, %rbx	# i = 1

.Li1:
	# For this i, j loop
	movq	$1, %r8	# j = 1

.Lj1:
	# k loop: k from 1 to n-2
	movq	$1, %r9	# k = 1

.Lk1:
	# Compute B[i][j][k] from A
	# center index = (i*n + j)*n + k
	# Let idx = i*n^2 + j*n + k

	# Compute base offset for this (i,j): (i*n + j)*n = i*n^2 + j*n
	# We'll compute this incrementally, but for simplicity compute directly

	# offset = i * n2 + j * n + k
	# We can compute: tmp = i * n2 + j * n, then add k

	# Let's use registers to track the current center offset
	# Actually, let me restructure to avoid recomputing

	# For now, compute index directly:
	# center_idx = i*n*n + j*n + k

	# Compute i*n*n
	movq	%r12, %rax	# n
	mulq	%r12	# rax = n*n = n2
	mulq	%rbx	# rax = i * n2

	# Add j*n
	movq	%r12, %rcx
	imulq	%r8, %rcx	# rcx = j * n
	addq	%rcx, %rax	# rax = i*n2 + j*n

	# Add k
	addq	%r9, %rax	# rax = center index

	# Load center: A[center]
	movq	%r14, %rbx	# A pointer (but we need to save rbx... let me rename)

	# Let me restructure with better register usage

	# I'll redo this more carefully with explicit register allocation

.Ltstep:
	# Pass 1: B = f(A)
	movq	%r12, %rax
	decq	%rax	# rax = n-2

	movq	$1, %rbx	# i

.Li1:
	movq	$1, %r8	# j

.Lj1:
	movq	$1, %r9	# k

.Lk1:
	# Compute center index in A: (i*n + j)*n + k
	# Let's compute step by step
	movq	%rbx, %rax	# i
	imulq	%r12, %rax	# i * n
	imulq	%r12, %rax	# i * n * n
	imulq	%r8, %rcx	# j * n (using rcx)
	addq	%rcx, %rax	# i*n^2 + j*n
	addq	%r9, %rax	# center index

	# A base + center*8
	movq	%rax, %rdx
	salq	%rdx, 3	# rdx = center * 8
	addq	%r14, %rdx	# rdx = &A[center]

	# Load center value
	movsd	(%rdx), %xmm0	# center = A[i][j][k]

	# Load 6 neighbors
	# A[i+1][j][k]: offset + n^2 * 8
	movq	%r12, %rdi
	mulq	%r12, %rdi	# n^2
	salq	%rdi, 3	# n^2 * 8
	addq	%r14, %rdi	# &A[0] + n^2*8 (this is A[n][0][0] roughly, but we need proper offset)

	# Actually, let me just compute each neighbor's index
	# A[i+1][j][k] index = center + n^2
	# A[i-1][j][k] index = center - n^2
	# A[i][j+1][k] index = center + n
	# A[i][j-1][k] index = center - n
	# A[i][j][k+1] index = center + 1
	# A[i][j][k-1] index = center - 1

	# We already have center in %rax (before we modified it)
	# Let me restructure

	# Let me use a cleaner approach:

.Ltstep:
	movq	%r12, %rax
	decq	%rax	# n-2

	movq	$1, %rbx	# i

.Li1:
	movq	$1, %r8	# j

.Lj1:
	movq	$1, %r9	# k

.Lk1:
	# Compute center index
	movq	%rbx, %r10	# i
	imulq	%r12, %r10	# i*n
	imulq	%r12, %r10	# i*n^2
	imulq	%r8, %r11	# j*n
	addq	%r11, %r10	# i*n^2 + j*n
	addq	%r9, %r10	# center index

	# A + center*8
	movq	%r10, %rdx
	salq	%rdx, 3
	addq	%r14, %rdx	# &A[center]

	# Load center
	movsd	(%rdx), %xmm0

	# n^2 * 8 for offset
	movq	%r12, %rax
	mulq	%r12, %rax	# n^2
	salq	%rax, 3	# n^2 * 8

	# n * 8
	movq	%r12, %rcx
	salq	%rcx, 3	# n * 8

	# A[i+1][j][k]
	movq	%rdx, %r11
	addq	%rax, %r11	# &A[center + n^2]
	movsd	(%r11), %xmm1

	# A[i-1][j][k]
	movq	%rdx, %r11
	subq	%rax, %r11	# &A[center - n^2]
	movsd	(%r11), %xmm2

	# A[i][j+1][k]
	movq	%rdx, %r11
	addq	%rcx, %r11	# &A[center + n]
	movsd	(%r11), %xmm3

	# A[i][j-1][k]
	movq	%rdx, %r11
	subq	%rcx, %r11	# &A[center - n]
	movsd	(%r11), %xmm4

	# A[i][j][k+1]
	movq	%rdx, %r11
	addq	$8, %r11	# &A[center + 1]
	movsd	(%r11), %xmm5

	# A[i][j][k-1]
	movq	%rdx, %r11
	subq	$8, %r11	# &A[center - 1]
	movsd	(%r11), %xmm6

	# Sum of 6 neighbors
	movsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm4, %xmm7
	addsd	%xmm5, %xmm7
	addsd	%xmm6, %xmm7

	# 0.125 * sum
	# 0.125 = 1/8
	# We can use multiply by 0.125 or shift right by 3 in float
	# Let's just multiply by constant

	# Use a constant in a register. Let me load 0.125 and 0.25
	# Actually, let me precompute them as immediates or from memory
	# For simplicity, use mulsd with an immediate-like approach

	# Let me define constants
	# 0.125 in double: 0x3FC0000000000000
	# 0.25 in double: 0x3FC0000000000000... wait
	# 0.25 = 2^-2, exponent = -2 + 1023 = 1021 = 0x3FD, mantissa = 0
	# So 0x3FC0000000000000? Let me compute:
	# 0.125 = 2^-3, exponent = -3 + 1023 = 1020 = 0x3FC
	# 0.25 = 2^-2, exponent = -2 + 1023 = 1021 = 0x3FD
	# So:
	# 0.125 = 0x3FC0000000000000
	# 0.25  = 0x3FD0000000000000

	# Load 0.125
	movq	$0x3FC0000000000000, %r11
	movq	%r11, %xmm1
	mulsd	%xmm1, %xmm7	# 0.125 * sum

	# 0.25 * center
	movq	$0x3FD0000000000000, %r11
	movq	%r11, %xmm1
	mulsd	%xmm1, %xmm0	# 0.25 * center

	# result = 0.25 * center + 0.125 * sum
	addsd	%xmm7, %xmm0

	# Store to B[center]
	movq	%r10, %rdx
	salq	%rdx, 3
	addq	%r15, %rdx	# &B[center]
	movsd	%xmm0, (%rdx)

	# Next k
	incq	%r9
	cmpq	%rax, %r9	# k <= n-2
	jle	.Lk1

	# Next j
	incq	%r8
	cmpq	%rax, %r8
	jle	.Lj1

	# Next i
	incq	%rbx
	cmpq	%rax, %rbx
	jle	.Li1

	# --- Pass 2: A = f(B) ---
	movq	%r12, %rax
	decq	%rax	# n-2

	movq	$1, %rbx	# i

.Li2:
	movq	$1, %r8	# j

.Lj2:
	movq	$1, %r9	# k

.Lk2:
	# Compute center index
	movq	%rbx, %r10
	imulq	%r12, %r10
	imulq	%r12, %r10
	imulq	%r8, %r11
	addq	%r11, %r10
	addq	%r9, %r10

	# B + center*8
	movq	%r10, %rdx
	salq	%rdx, 3
	addq	%r15, %rdx	# &B[center]

	movsd	(%rdx), %xmm0	# center from B

	movq	%r12, %rax
	mulq	%r12, %rax
	salq	%rax, 3	# n^2 * 8

	movq	%r12, %rcx
	salq	%rcx, 3	# n * 8

	# B[i+1][j][k]
	movq	%rdx, %r11
	addq	%rax, %r11
	movsd	(%r11), %xmm1

	# B[i-1][j][k]
	movq	%rdx, %r11
	subq	%rax, %r11
	movsd	(%r11), %xmm2

	# B[i][j+1][k]
	movq	%rdx, %r11
	addq	%rcx, %r11
	movsd	(%r11), %xmm3

	# B[i][j-1][k]
	movq	%rdx, %r11
	subq	%rcx, %r11
	movsd	(%r11), %xmm4

	# B[i][j][k+1]
	movq	%rdx, %r11
	addq	$8, %r11
	movsd	(%r11), %xmm5

	# B[i][j][k-1]
	movq	%rdx, %r11
	subq	$8, %r11
	movsd	(%r11), %xmm6

	movsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm4, %xmm7
	addsd	%xmm5, %xmm7
	addsd	%xmm6, %xmm7

	movq	$0x3FC0000000000000, %r11
	movq	%r11, %xmm1
	mulsd	%xmm1, %xmm7

	movq	$0x3FD0000000000000, %r11
	movq	%r11, %xmm1
	mulsd	%xmm1, %xmm0

	addsd	%xmm7, %xmm0

	# Store to A[center]
	movq	%r10, %rdx
	salq	%rdx, 3
	addq	%r14, %rdx
	movsd	%xmm0, (%rdx)

	incq	%r9
	cmpq	%rax, %r9
	jle	.Lk2

	incq	%r8
	cmpq	%rax, %r8
	jle	.Lj2

	incq	%rbx
	cmpq	%rax, %rbx
	jle	.Li2

	# Decrement timestep counter
	decq	%r13
	jne	.Ltstep

	# Restore registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r12
	popq	%rbx
	ret

	.size	heat3d, .-heat3d
