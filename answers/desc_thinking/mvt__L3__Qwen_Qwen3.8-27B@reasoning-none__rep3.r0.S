	.text
	.globl mvt
	.type mvt, @function

mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# System V AMD64 ABI:
	#   %rdi = n
	#   %rsi = x1
	#   %rdx = x2
	#   %rcx = y_1
	#   %r8  = y_2
	#   %r9  = A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %r11		# r11 = y_2
	movq	%r9,  %r10		# r10 = A

	# We need to compute:
	#   x1[i] += sum_j A[i][j] * y_1[j]    for i in [0, n)
	#   x2[i] += sum_j A[j][i] * y_2[j] = sum_j A[j*n + i] * y_2[j]  for i in [0, n)
	#
	# For x1: for each row i, we compute dot product of A[i*n .. i*n+n-1] with y_1[0..n-1], add to x1[i].
	# For x2: for each column i, we compute sum over j of A[j*n + i] * y_2[j], add to x2[i].
	#
	# Both can be done with loops. Let's do two separate loops for clarity.
	#
	# We'll use SSE2 for 8-byte double operations. We could use AVX (256-bit) to process 4 doubles at a time,
	# but let's stick with SSE2 for simplicity and correctness, or use AVX where beneficial.
	#
	# Actually, let's use SSE2 (128-bit, 2 doubles at a time) for simplicity. We can unroll or not.
	# Given that n is runtime, we'll do a simple loop.

	# --- Part 1: x1[i] += sum_j A[i][j] * y_1[j] ---
	# For each i from 0 to n-1:
	#   load x1[i]
	#   accumulate = 0
	#   for j from 0 to n-1:
	#     load A[i*n + j]
	#     load y_1[j]
	#     accumulate += A[i][j] * y_1[j]
	#   x1[i] = x1[i] + accumulate

	# We'll use a scalar loop for clarity. Let me use registers:
	#   %r12 = n
	#   %r13 = x1
	#   %r15 = y_1
	#   %r10 = A

	# Outer loop counter for i
	movq	$0, %rcx		# i = 0
.L1_outer:
	cmpq	%r12, %rcx
	je	.L1_done

	# i = %rcx
	# Base pointer for row i of A: A + i*n
	movq	%r12, %rax
	imulq	%rcx, %rax		# rax = i * n
	addq	%r10, %rax		# rax = &A[i*n]

	# Load x1[i]
	movsd	(%r13, %rcx, 8), %xmm0	# xmm0 = x1[i]

	# Accumulator
	pxor	%xmm1, %xmm1		# xmm1 = 0.0

	# Inner loop: j from 0 to n-1
	movq	$0, %rdx		# j = 0
.L1_inner:
	cmpq	%r12, %rdx
	je	.L1_inner_done

	# Load A[i][j]
	movsd	(%rax, %rdx, 8), %xmm2	# xmm2 = A[i*n + j]
	# Load y_1[j]
	movsd	(%r15, %rdx, 8), %xmm3	# xmm3 = y_1[j]
	# Multiply
	mulsd	%xmm3, %xmm2		# xmm2 = A[i][j] * y_1[j]
	# Add to accumulator
	addsd	%xmm2, %xmm1		# xmm1 += A[i][j] * y_1[j]

	incq	%rdx
	jmp	.L1_inner
.L1_inner_done:

	# x1[i] += accumulate
	addsd	%xmm1, %xmm0		# xmm0 = x1[i] + sum
	movsd	%xmm0, (%r13, %rcx, 8)	# store back to x1[i]

	incq	%rcx
	jmp	.L1_outer
.L1_done:

	# --- Part 2: x2[i] += sum_j A[j][i] * y_2[j] ---
	# For each i from 0 to n-1:
	#   accumulate = 0
	#   for j from 0 to n-1:
	#     load A[j*n + i]
	#     load y_2[j]
	#     accumulate += A[j][i] * y_2[j]
	#   x2[i] += accumulate

	# %r14 = x2
	# %r11 = y_2
	# %r10 = A

	movq	$0, %rcx		# i = 0
.L2_outer:
	cmpq	%r12, %rcx
	je	.L2_done

	# i = %rcx
	# Accumulator
	pxor	%xmm1, %xmm1		# xmm1 = 0.0

	# Inner loop: j from 0 to n-1
	movq	$0, %rdx		# j = 0
.L2_inner:
	cmpq	%r12, %rdx
	je	.L2_inner_done

	# Compute index: j * n + i
	movq	%r12, %rax
	imulq	%rdx, %rax		# rax = j * n
	addq	%rcx, %rax		# rax = j * n + i
	# Load A[j][i]
	movsd	(%r10, %rax, 8), %xmm2	# xmm2 = A[j*n + i]
	# Load y_2[j]
	movsd	(%r11, %rdx, 8), %xmm3	# xmm3 = y_2[j]
	# Multiply
	mulsd	%xmm3, %xmm2		# xmm2 = A[j][i] * y_2[j]
	# Add to accumulator
	addsd	%xmm2, %xmm1		# xmm1 += A[j][i] * y_2[j]

	incq	%rdx
	jmp	.L2_inner
.L2_inner_done:

	# x2[i] += accumulate
	movsd	(%r14, %rcx, 8), %xmm0	# xmm0 = x2[i]
	addsd	%xmm1, %xmm0		# xmm0 = x2[i] + sum
	movsd	%xmm0, (%r14, %rcx, 8)	# store back to x2[i]

	incq	%rcx
	jmp	.L2_outer
.L2_done:

	ret
	.size mvt, .-mvt
