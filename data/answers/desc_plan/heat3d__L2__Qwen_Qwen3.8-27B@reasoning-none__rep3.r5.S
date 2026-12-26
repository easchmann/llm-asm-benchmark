	.text
	.globl heat3d
	.type  heat3d, @function

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments:
	# %rdi = tsteps
	# %rsi = n
	# %rdx = A
	# %rcx = B

	movq	%rdi, %r14
	movq	%rsi, %r15
	movq	%rdx, %r12
	movq	%rcx, %r13

	# Compute strides
	# row_stride = n * 8 bytes
	movq	%r15, %rbx
	shlq	$3, %rbx

	# plane_stride = n * n * 8 bytes
	movq	%r15, %r11
	imulq	%r15, %r11
	shlq	$3, %r11
	movq	%r11, %rbp

	# Loop counter for tsteps
	cmpq	$0, %r14
	jle	.Ldone

.Ltsteps:
	# Pass 1: A -> B
	movq	%r12, %r8		# read from A
	movq	%r13, %r9		# write to B
	jmp	.Lpass

.Lpass2:
	# Pass 2: B -> A
	movq	%r13, %r8		# read from B
	movq	%r12, %r9		# write to A

.Lpass:
	# i loop: 1 to n-2
	movq	$1, %r10
	leaq	-2(%r15), %r11		# n-2

.Li:
	# Compute i * plane_stride
	movq	%r10, %rax
	imulq	%rbp, %rax

	# j loop: 1 to n-2
	movq	$1, %r13
	leaq	-2(%r15), %r14

.Lj:
	# Compute (i*n + j) * n * 8 = i*plane_stride + j*row_stride
	movq	%r13, %r15
	imulq	%rbx, %r15
	addq	%rax, %r15		# r15 = base offset for row (i, j)

	# k loop: 1 to n-2
	movq	$1, %r10
	leaq	-2(%r15), %rax		# n-2 (reuse rax since we're done with it for i)

.Lk:
	# Compute offset for k
	movq	%r10, %r11
	shlq	$3, %r11
	addq	%r15, %r11		# r11 = base + (i*n+j)*n*8 + k*8

	# Load center
	movsd	(%r8, %r11, 1), %xmm0

	# Load i+1, i-1
	movq	%r11, %r12
	addq	%rbp, %r12
	movsd	(%r8, %r12, 1), %xmm1		# A[i+1][j][k]
	subq	%rbp, %r12

	movsd	(%r8, %r12, 1), %xmm2		# A[i-1][j][k]

	# Load j+1, j-1
	movq	%r11, %r12
	addq	%rbx, %r12
	movsd	(%r8, %r12, 1), %xmm3		# A[i][j+1][k]
	subq	%rbx, %r12

	movsd	(%r8, %r12, 1), %xmm4		# A[i][j-1][k]

	# Load k+1, k-1
	movq	%r11, %r12
	addq	$8, %r12
	movsd	(%r8, %r12, 1), %xmm5		# A[i][j][k+1]
	subq	$16, %r12
	movsd	(%r8, %r12, 1), %xmm6		# A[i][j][k-1]

	# D_i = A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]
	# D_j = A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k]
	# D_k = A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]
	# Sum = D_i + D_j + D_k = (x1 + x2 + x3 + x4 + x5 + x6) - 6*x0

	# Compute sum of neighbors
	addsd	%xmm1, %xmm2, %xmm7
	addsd	%xmm3, %xmm4, %xmm8
	addsd	%xmm5, %xmm6, %xmm9

	addsd	%xmm7, %xmm8, %xmm7
	addsd	%xmm7, %xmm9, %xmm7

	# Compute 6 * center
	movsd	$6.0, %xmm10
	mulsd	%xmm0, %xmm10

	# Sum = neighbor_sum - 6*center
	subsd	%xmm10, %xmm7

	# Result = center + 0.125 * Sum
	movsd	$0.125, %xmm11
	mulsd	%xmm7, %xmm11
	addsd	%xmm0, %xmm11

	# Store result
	storesd	%xmm11, (%r9, %r11, 1)

	# Increment k
	addq	$1, %r10
	cmpq	%rax, %r10
	jle	.Lk

	# Increment j
	addq	$1, %r13
	cmpq	%r14, %r13
	jle	.Lj

	# Increment i
	addq	$1, %r10
	cmpq	%r11, %r10
	jle	.Li

	# Go to next pass or done
	jmp	.Lpass2

	# Decrement tsteps
	decq	%r14
	jg	.Ltsteps

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size heat3d, .-heat3d
