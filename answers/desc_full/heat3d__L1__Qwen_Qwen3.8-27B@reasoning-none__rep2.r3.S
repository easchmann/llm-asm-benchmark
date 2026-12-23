	.text
	.globl	heat3d
	.type	heat3d, @function

# 0.125 as double (64-bit)
	.section .rodata
.LC_0125:
	.quad	0x3FB0000000000000	# 0.125
.LC_025:
	.quad	0x3FC0000000000000	# 0.25
	.previous

heat3d:
	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Register assignments:
	# %r12 = n
	# %r13 = n2 = n*n (as index, not bytes)
	# %r14 = A pointer
	# %r15 = B pointer
	# %rbx = tsteps counter
	# %r8 = i
	# %r9 = j
	# %r10 = k
	# %r11 = temp for offsets

	movq	%rsi, %r12		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# B
	movq	%rdi, %rbx		# tsteps

	# Compute n2 = n * n
	movq	%r12, %rax
	mulq	%r12			# rax = n*n
	movq	%rax, %r13		# r13 = n2

	# Precompute byte offsets:
	# n2_bytes = n2 * 8
	# n_bytes = n * 8
	movq	%r13, %rax
	shlq	$3, %rax		# rax = n2 * 8 = offset for i-direction in bytes
	movq	%rax, %r11		# save n2_bytes in r11

	movq	%r12, %rax
	shlq	$3, %rax		# rax = n * 8 = offset for j-direction in bytes
	movq	%rax, %rcx		# save n_bytes in rcx

	# Load constant 0.125 into xmm0 for use in computation
	movsd	.LC_0125(%rip), %xmm0

	# Load constant 0.25 into xmm4 for use in computation
	movsd	.LC_025(%rip), %xmm4

.Ltstep_loop:
	# Pass 1: B[i][j][k] = f(A) for interior points
	movq	%r12, %rax
	decq	%rax			# rax = n-2 (max interior index)

	movq	$1, %r8		# i = 1
.Li1_loop:
	movq	$1, %r9		# j = 1
.Lj1_loop:
	movq	$1, %r10		# k = 1
.Lk1_loop:
	# Compute center index: i*n2 + j*n + k
	movq	%r8, %rax
	imulq	%r13, %rax	# rax = i * n2
	movq	%r9, %rcx
	imulq	%r12, %rcx	# rcx = j * n
	addq	%rcx, %rax	# rax = i*n2 + j*n
	addq	%r10, %rax	# rax = center index

	# Compute address of A[center]
	movq	%rax, %rdx
	shlq	$3, %rdx		# rdx = center * 8
	addq	%r14, %rdx	# rdx = &A[center]

	# Save center address
	movq	%rdx, %r11		# r11 = &A[center]

	# Load center value
	movsd	(%r11), %xmm1	# center = A[i][j][k]

	# Load 6 neighbors from A
	# A[i+1][j][k] = A[center + n2]
	movq	%r11, %r10
	addq	%r13, %r10		# r10 = center + n2 (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center + n2]
	movsd	(%r10), %xmm2

	# A[i-1][j][k] = A[center - n2]
	movq	%r11, %r10
	subq	%r13, %r10		# r10 = center - n2 (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center - n2]
	movsd	(%r10), %xmm3

	# A[i][j+1][k] = A[center + n]
	movq	%r11, %r10
	addq	%r12, %r10		# r10 = center + n (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center + n]
	movsd	(%r10), %xmm5

	# A[i][j-1][k] = A[center - n]
	movq	%r11, %r10
	subq	%r12, %r10		# r10 = center - n (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center - n]
	movsd	(%r10), %xmm6

	# A[i][j][k+1] = A[center + 1]
	movq	%r11, %r10
	addq	$1, %r10		# r10 = center + 1 (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center + 1]
	movsd	(%r10), %xmm7

	# A[i][j][k-1] = A[center - 1]
	movq	%r11, %r10
	subq	$1, %r10		# r10 = center - 1 (index)
	shlq	$3, %r10
	addq	%r14, %r10		# r10 = &A[center - 1]
	movsd	(%r10), %xmm8

	# Sum of 6 neighbors: xmm2 + xmm3 + xmm5 + xmm6 + xmm7 + xmm8
	addsd	%xmm3, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2
	addsd	%xmm7, %xmm2
	addsd	%xmm8, %xmm2	# xmm2 = sum of 6 neighbors

	# Compute 0.125 * sum
	movsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3	# xmm3 = 0.125 * sum

	# Compute 0.25 * center
	mulsd	%xmm4, %xmm1	# xmm1 = 0.25 * center

	# Add: result = 0.25 * center + 0.125 * sum6
	addsd	%xmm3, %xmm1	# xmm1 = result

	# Store to B[center]
	# r11 = &A[center], need &B[center]
	movq	%r11, %rdx
	subq	%r14, %rdx		# rdx = offset from A to this element
	addq	%r15, %rdx		# rdx = &B[center]
	movsd	%xmm1, (%rdx)

	# Next k
	incq	%r10
	cmpq	%rax, %r10		# k <= n-2?
	jbe	.Lk1_loop

	# Next j
	incq	%r9
	cmpq	%rax, %r9		# j <= n-2?
	jbe	.Lj1_loop

	# Next i
	incq	%r8
	cmpq	%rax, %r8		# i <= n-2?
	jbe	.Li1_loop

	# Pass 2: A[i][j][k] = f(B) for interior points
	movq	%r12, %rax
	decq	%rax			# rax = n-2 (max interior index)

	movq	$1, %r8		# i = 1
.Li2_loop:
	movq	$1, %r9		# j = 1
.Lj2_loop:
	movq	$1, %r10		# k = 1
.Lk2_loop:
	# Compute center index: i*n2 + j*n + k
	movq	%r8, %rax
	imulq	%r13, %rax	# rax = i * n2
	movq	%r9, %rcx
	imulq	%r12, %rcx	# rcx = j * n
	addq	%rcx, %rax	# rax = i*n2 + j*n
	addq	%r10, %rax	# rax = center index

	# Compute address of B[center]
	movq	%rax, %rdx
	shlq	$3, %rdx		# rdx = center * 8
	addq	%r15, %rdx	# rdx = &B[center]

	# Save center address
	movq	%rdx, %r11		# r11 = &B[center]

	# Load center value
	movsd	(%r11), %xmm1	# center = B[i][j][k]

	# Load 6 neighbors from B
	# B[i+1][j][k] = B[center + n2]
	movq	%r11, %r10
	addq	%r13, %r10		# r10 = center + n2 (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center + n2]
	movsd	(%r10), %xmm2

	# B[i-1][j][k] = B[center - n2]
	movq	%r11, %r10
	subq	%r13, %r10		# r10 = center - n2 (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center - n2]
	movsd	(%r10), %xmm3

	# B[i][j+1][k] = B[center + n]
	movq	%r11, %r10
	addq	%r12, %r10		# r10 = center + n (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center + n]
	movsd	(%r10), %xmm5

	# B[i][j-1][k] = B[center - n]
	movq	%r11, %r10
	subq	%r12, %r10		# r10 = center - n (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center - n]
	movsd	(%r10), %xmm6

	# B[i][j][k+1] = B[center + 1]
	movq	%r11, %r10
	addq	$1, %r10		# r10 = center + 1 (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center + 1]
	movsd	(%r10), %xmm7

	# B[i][j][k-1] = B[center - 1]
	movq	%r11, %r10
	subq	$1, %r10		# r10 = center - 1 (index)
	shlq	$3, %r10
	addq	%r15, %r10		# r10 = &B[center - 1]
	movsd	(%r10), %xmm8

	# Sum of 6 neighbors
	addsd	%xmm3, %xmm2
	addsd	%xmm5, %xmm2
	addsd	%xmm6, %xmm2
	addsd	%xmm7, %xmm2
	addsd	%xmm8, %xmm2	# xmm2 = sum of 6 neighbors

	# Compute 0.125 * sum
	movsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3	# xmm3 = 0.125 * sum

	# Compute 0.25 * center
	mulsd	%xmm4, %xmm1	# xmm1 = 0.25 * center

	# Add: result = 0.25 * center + 0.125 * sum6
	addsd	%xmm3, %xmm1	# xmm1 = result

	# Store to A[center]
	# r11 = &B[center], need &A[center]
	movq	%r11, %rdx
	subq	%r15, %rdx		# rdx = offset from B to this element
	addq	%r14, %rdx		# rdx = &A[center]
	movsd	%xmm1, (%rdx)

	# Next k
	incq	%r10
	cmpq	%rax, %r10		# k <= n-2?
	jbe	.Lk2_loop

	# Next j
	incq	%r9
	cmpq	%rax, %r9		# j <= n-2?
	jbe	.Lj2_loop

	# Next i
	incq	%r8
	cmpq	%rax, %r8		# i <= n-2?
	jbe	.Li2_loop

	# Decrement tsteps counter
	decq	%rbx
	jne	.Ltstep_loop

	# Restore callee-saved registers
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	heat3d, .-heat3d
