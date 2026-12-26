	.text
	.globl trmm
	.p2align 4

# trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64 ABI:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# B = alpha * A^T * B
# A is m x m unit lower triangular (row-major)
# B is m x n (row-major)
#
# A^T is upper triangular. (A^T)_{i,j} = A_{j,i} for j < i, and 1 for i == j, and 0 for j > i.
#
# B_new[i,j] = alpha * sum_{k=0}^{i} (A^T)_{i,k} * B[k,j]
#            = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])

trmm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movsd	%xmm0, -8(%rbp)	# save alpha
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# If m == 0, nothing to do (but problem says m >= 1)
	cmpq	$0, %r12
	je	.Lend

	# We iterate i from m-1 down to 0.
	# For each i:
	#   acc[j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
	#   result[i][j] = alpha * acc[j]

	movq	%r12, %rax
	decq	%rax		# i = m-1
	cmpq	$-1, %rax
	jl	.Lend

.Louter:
	# i is in %rax
	# Compute for each j in [0, n):
	#   B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])

	# Process n columns one by one (scalar path for simplicity and correctness)
	movq	$0, %r8		# r8 = current column offset

	cmpq	%r13, %r8
	je	.Lnext_row

.Lscalar_j:
	# j = r8
	# acc = B[i*n + r8]
	movq	%r13, %r9
	imulq	%rax, %r9	# r9 = i*n
	addq	%r8, %r9	# r9 = i*n + j
	shlq	$3, %r9		# r9 = byte offset
	leaq	(%r15, %r9), %r9	# r9 = &B[i*n+j]
	vmovsd	(%r9), %xmm0	# xmm0 = B[i][j]

	# For k = i+1 to m-1:
	movq	%rax, %r11
	addq	$1, %r11		# r11 = k_start = i+1

	cmpq	%r12, %r11		# compare with m
	je	.Lscalar_mult

.Lscalar_k:
	# r11 = k
	# A[k*m + i]
	movq	%r12, %r10
	imulq	%r11, %r10	# r10 = k*m
	addq	%rax, %r10	# r10 = k*m + i
	shlq	$3, %r10		# r10 = byte offset
	leaq	(%r14, %r10), %r10
	vmovsd	(%r10), %xmm1	# xmm1 = A[k][i]

	# B[k*n + j]
	movq	%r13, %r10
	imulq	%r11, %r10	# r10 = k*n
	addq	%r8, %r10	# r10 = k*n + j
	shlq	$3, %r10		# r10 = byte offset
	leaq	(%r15, %r10), %r10
	vmovsd	(%r10), %xmm2	# xmm2 = B[k][j]

	# acc += A[k][i] * B[k][j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Lscalar_k

.Lscalar_mult:
	# Multiply by alpha
	vmovsd	-8(%rbp), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0

	# Store back to B[i*n + j]
	movq	%r13, %r10
	imulq	%rax, %r10	# r10 = i*n
	addq	%r8, %r10	# r10 = i*n + j
	shlq	$3, %r10		# r10 = byte offset
	leaq	(%r15, %r10), %r10
	vmovsd	%xmm0, (%r10)

	addq	$1, %r8
	cmpq	%r13, %r8
	jl	.Lscalar_j

.Lnext_row:
	# Decrement i
	decq	%rax
	cmpq	$-1, %rax
	jge	.Louter

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size trmm, .-trmm
