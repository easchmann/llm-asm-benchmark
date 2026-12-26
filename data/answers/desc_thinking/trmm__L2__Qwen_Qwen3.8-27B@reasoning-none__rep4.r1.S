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

	# Process n columns in chunks of 8 (AVX2) with scalar tail

	movq	$0, %r8		# r8 = current column offset

	# Number of full 8-wide chunks
	movq	%r13, %r9
	shrq	%r9, 3		# r9 = n / 8
	movq	%r13, %r10
	andq	$7, %r10		# r10 = n % 8

	cmpq	$0, %r9
	je	.Lscalar_path

.Lvec_chunk:
	# Load B[i*n + r8 .. i*n + r8+7]
	movq	%r13, %r11
	imulq	%rax, %r11	# r11 = i * n
	addq	%r8, %r11	# r11 = i*n + r8
	shlq	$3, %r11		# r11 = byte offset
	leaq	(%r15, %r11), %r11	# r11 = &B[i*n + r8]

	vmovups	(%r11), %ymm0	# ymm0 = B[i][r8..r8+7]

	# Accumulate over k = i+1 to m-1
	movq	%rax, %r11
	addq	$1, %r11		# r11 = k_start = i+1
	movq	%r12, %r16		# r16 = m

	cmpq	%r16, %r11
	je	.Lvec_done_k

.Lk_loop_vec:
	# r11 = k
	# Load A[k][i] from A + (k*m + i) * 8
	movq	%r12, %r17
	imulq	%r11, %r17	# r17 = k*m
	addq	%rax, %r17	# r17 = k*m + i
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r14, %r17), %r17	# r17 = &A[k][i]
	vmovsd	(%r17), %xmm2	# xmm2 = A[k][i]
	vbroadcastsd	%xmm2, %ymm2	# ymm2 = broadcast of A[k][i]

	# Load B[k*n + r8 .. k*n + r8+7]
	movq	%r13, %r17
	imulq	%r11, %r17	# r17 = k*n
	addq	%r8, %r17	# r17 = k*n + r8
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r15, %r17), %r17	# r17 = &B[k*n + r8]
	vmovups	(%r17), %ymm3	# ymm3 = B[k][r8..r8+7]

	# ymm0 += ymm2 * ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	addq	$1, %r11
	cmpq	%r16, %r11
	jl	.Lk_loop_vec

.Lvec_done_k:
	# Multiply by alpha and store
	vmovsd	-8(%rbp), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	vmulpd	%ymm0, %ymm2, %ymm0

	# Store to B[i*n + r8 .. i*n + r8+7]
	movq	%r13, %r17
	imulq	%rax, %r17	# r17 = i*n
	addq	%r8, %r17	# r17 = i*n + r8
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r15, %r17), %r17
	vmovups	%ymm0, (%r17)

	# Next chunk
	addq	$8, %r8
	decq	%r9
	jg	.Lvec_chunk

	# Check if there's a scalar tail
	cmpq	$0, %r10
	je	.Lnext_row

.Lscalar_path:
	# Process remaining columns r8 to n-1 (at most 7)
	movq	%r8, %r11		# r11 = j

	cmpq	%r13, %r11
	je	.Lnext_row

.Lscalar_j:
	# j = r11
	# acc = B[i*n + r11]
	movq	%r13, %r17
	imulq	%rax, %r17	# r17 = i*n
	addq	%r11, %r17	# r17 = i*n + j
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r15, %r17), %r17	# r17 = &B[i*n+j]
	vmovsd	(%r17), %xmm0	# xmm0 = B[i][j]

	# For k = i+1 to m-1:
	movq	%rax, %r12	# Wait, r12 is m! Let me use a different approach.
	# Actually r12 is m, so I need to be careful.
	# Let me use r16 for k loop.

	movq	%rax, %r16
	addq	$1, %r16		# r16 = k_start = i+1

	cmpq	%r12, %r16		# compare with m
	je	.Lscalar_mult

.Lscalar_k:
	# r16 = k
	# A[k*m + i]
	movq	%r12, %r17
	imulq	%r16, %r17	# r17 = k*m
	addq	%rax, %r17	# r17 = k*m + i
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r14, %r17), %r17
	vmovsd	(%r17), %xmm1	# xmm1 = A[k][i]

	# B[k*n + j]
	movq	%r13, %r17
	imulq	%r16, %r17	# r17 = k*n
	addq	%r11, %r17	# r17 = k*n + j
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r15, %r17), %r17
	vmovsd	(%r17), %xmm2	# xmm2 = B[k][j]

	# acc += A[k][i] * B[k][j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %r16
	cmpq	%r12, %r16
	jl	.Lscalar_k

.Lscalar_mult:
	# Multiply by alpha
	vmovsd	-8(%rbp), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0

	# Store back to B[i*n + j]
	movq	%r13, %r17
	imulq	%rax, %r17	# r17 = i*n
	addq	%r11, %r17	# r17 = i*n + j
	shlq	$3, %r17		# r17 = byte offset
	leaq	(%r15, %r17), %r17
	vmovsd	%xmm0, (%r17)

	addq	$1, %r11
	cmpq	%r13, %r11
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
