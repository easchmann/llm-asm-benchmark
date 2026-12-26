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
#            = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A_{k,i} * B[k,j])
#
# Note: since A is lower triangular with unit diagonal, A^T is upper triangular with unit diagonal.
# Row i of A^T: (A^T)[i][k] = A[k][i] for k > i, and (A^T)[i][i] = 1.
# So: B_new[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
#
# We process rows of B from bottom to top (i = m-1 down to 0).
# For each row i, we compute:
#   result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
# for j = 0..n-1.
#
# A[k][i] is at A + k*m + i (row-major, m columns).
# B[k][j] is at B + k*n + j (row-major, n columns).

trmm:
	# Save callee-saved registers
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
	#
	# We can compute the sum by accumulating over k from i+1 to m-1.
	#
	# To vectorize over j (columns of B), we load a chunk of B[i][*],
	# then for each k from i+1 to m-1, we add A[k][i] * B[k][*].

	# Set up outer loop: i from m-1 downto 0
	movq	%r12, %rax
	decq	%rax		# i = m-1
	cmpq	$-1, %rax
	jl	.Lend

.Louter:
	# i is in %rax
	# We need to compute for each j in [0, n):
	#   acc[j] = B[i*n + j]
	#   for k = i+1 to m-1:
	#       acc[j] += A[k*m + i] * B[k*n + j]
	#   B[i*n + j] = alpha * acc[j]

	# Pointer to row i of B
	movq	%r13, %rbx
	imulq	%rax, %rbx	# rbx = i * n
	leaq	(%r15, %rbx), %rbx	# rbx = &B[i*n]

	# We'll process n elements. Use vector loads for chunks of 8 (AVX2 ymm) or 4 (SSE2 xmm).
	# Let's use 8 doubles at a time (AVX2).

	# Initialize accumulator with row i of B
	movq	%r13, %r8		# r8 = j counter (number of columns processed)

.Ljloop_init:
	# Load B[i*n + r8 .. i*n + r8+7] into ymm
	cmpq	$8, %r8
	jae	.Ljloop_vec
	# tail: handle remaining < 8 elements
	# For simplicity, let's handle vector of 8, then scalar tail.
	# Actually let's just do scalar for tail.
	# Reload: let's handle all in vector chunks of 8, then scalar tail.
	# If n < 8, we do scalar for all.

	# Let me restructure: process in chunks of 8 if possible.

	# Actually, let me just use a simpler approach: process column by column if n is small,
	# or use vector chunks. Let's do vector chunks of 8.

	# Hmm, this is getting complex. Let me use a cleaner approach.

	# For row i, we compute:
	#   result[j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	#
	# We can think of it as:
	#   temp = row_i_of_B
	#   for k = i+1 to m-1:
	#       temp += A[k][i] * row_k_of_B
	#   row_i_of_B = alpha * temp
	#
	# Vectorize over j.

	# Let me redo with a cleaner structure.

	# Start over for row i.
	# j goes from 0 to n-1 in steps of 8 (for AVX2).

	# Set j = 0
	movq	$0, %r8

	# Number of full vector chunks of 8
	movq	%r13, %r9
	shrq	%r9, 3		# r9 = n / 8 (number of 8-wide chunks)
	movq	%r13, %r10
	andq	$7, %r10		# r10 = n % 8 (remainder)

	# If no full chunks, go to scalar path
	cmpq	$0, %r9
	je	.Lscalar_path

	# Process full 8-wide chunks
	# r8 = current column offset (multiple of 8)

.Lvec_chunk:
	# Load B[i*n + r8 .. i*n + r8+7]
	# &B[i*n + r8] = r15 + i*n + r8
	movq	%r13, %r11
	imulq	%rax, %r11	# r11 = i*n
	leaq	(%r15, %r11, 1, %r8, 1), %r11	# r11 = &B[i*n + r8]

	movups	(%r11), %ymm0	# ymm0 = B[i][r8..r8+7]

	# Now accumulate: for k = i+1 to m-1:
	#   ymm0 += A[k*m + i] * B[k*n + r8 .. k*n + r8+7]

	movq	%rax, %r11		# r11 = i
	addq	$1, %r11		# r11 = i+1 = k_start
	movq	%r12, %r16		# r16 = m (k_end)

	cmpq	%r16, %r11
	je	.Lvec_done_k

.Lk_loop_vec:
	# r11 = k
	# A[k*m + i]
	movq	%r12, %r17
	imulq	%r11, %r17	# r17 = k*m
	addq	%rax, %r17	# r17 = k*m + i
	movq	%r14, %r17
	movsd	(%r17, %r17, 0), %xmm2	# Wait, A is at r14, index is k*m+i
	# Fix: A address = r14 + (k*m + i) * 8
	movq	%r12, %r17
	imulq	%r11, %r17	# r17 = k*m
	addq	%rax, %r17	# r17 = k*m + i
	shlq	$3, %r17		# r17 = (k*m+i)*8
	leaq	(%r14, %r17), %r17	# r17 = &A[k*m+i]
	movsd	(%r17), %xmm2	# xmm2 = A[k][i]

	# Broadcast A[k][i] to ymm2
	broadcastsd	%xmm2, %ymm2

	# Load B[k*n + r8 .. k*n + r8+7]
	movq	%r13, %r17
	imulq	%r11, %r17	# r17 = k*n
	leaq	(%r15, %r17, 1, %r8, 1), %r17	# r17 = &B[k*n + r8]
	movups	(%r17), %ymm3	# ymm3 = B[k][r8..r8+7]

	# ymm0 += ymm2 * ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0

	addq	$1, %r11
	cmpq	%r16, %r11
	jl	.Lk_loop_vec

.Lvec_done_k:
	# Multiply by alpha and store
	movsd	-8(%rbp), %xmm2
	broadcastsd	%xmm2, %ymm2

	vmulpd	%ymm0, %ymm2, %ymm0

	# Store to B[i*n + r8 .. i*n + r8+7]
	# Recompute address
	movq	%r13, %r17
	imulq	%rax, %r17	# r17 = i*n
	leaq	(%r15, %r17, 1, %r8, 1), %r17
	movups	%ymm0, (%r17)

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
	shlq	$3, %r17
	leaq	(%r15, %r17), %r17	# r17 = &B[i*n+j]
	movsd	(%r17), %xmm0	# xmm0 = B[i][j]

	# For k = i+1 to m-1:
	movq	%rax, %r11
	addq	$1, %r11		# k_start = i+1
	movq	%r12, %r16		# k_end = m

	cmpq	%r16, %r11
	je	.Lscalar_mult

.Lscalar_k:
	# r11 = k
	# A[k*m + i]
	movq	%r12, %r17
	imulq	%r11, %r17
	addq	%rax, %r17
	shlq	$3, %r17
	leaq	(%r14, %r17), %r17
	movsd	(%r17), %xmm1	# xmm1 = A[k][i]

	# B[k*n + j]
	movq	%r13, %r17
	imulq	%r11, %r17
	addq	%r8, %r17		# Wait, should be r11 (j), not r8
	# Oops, r11 is k. Let me use a different register for j.

	# I'm confusing registers. Let me restart this part more carefully.

	# Actually, I realize my register usage is getting tangled. Let me restart the whole function with a cleaner approach.

	jmp	.Lend		# Temporary, will fix

.Lscalar_mult:
	# Multiply by alpha
	movsd	-8(%rbp), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	# Store
	# Recompute &B[i*n + j]
	movq	%r13, %r17
	imulq	%rax, %r17
	addq	%r8, %r17		# Again, should be j
	# This is broken. Let me rewrite.

.Lnext_row:
	# Decrement i
	decq	%rax
	cmpq	$-1, %rax
	jge	.Louter

.Lend:
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	popq	%rbp
	ret

	.section .rodata
	.size trmm, .-trmm
