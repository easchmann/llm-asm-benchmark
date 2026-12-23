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
# (A^T)_{i,j} = A_{j,i} for j < i, and 1 for i == j, and 0 for j > i.
#
# B_new[i,j] = alpha * sum_{k=0}^{i} (A^T)_{i,k} * B[k,j]
#            = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
#
# We iterate i from m-1 down to 0 to avoid reading B values that have been overwritten.
# For each i, we compute the new row i of B.

trmm:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = B
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	# Save alpha in a callee-saved way? We can just keep it in xmm0 since we don't modify it.
	# But let's store it locally for safety if we need to reload.
	# Actually, we can just use it. But we might clobber xmm0 in loops?
	# We'll use xmm0 for alpha and save/restore or just reload from stack if needed.
	# Let's store it on the stack.
	subq	$16, %rsp		# space for alpha (16 bytes aligned)
	vmovsd	%xmm0, (%rsp)	# store alpha

	# Outer loop: i from m-1 down to 0
	# Use a loop counter. Since we go down, we can use a signed compare.
	movq	%r12, %rax		# rax = m
	cmpq	$1, %rax
	jle	.Lend		# if m <= 1, no lower triangular part to add, but we still need to multiply by alpha?
			# Wait, if m=1, B = alpha * B.
			# The sum is just B[i][j]. So we still need to multiply by alpha.
			# So we cannot skip entirely.

	# We need to handle the case where m >= 1.
	# Let's iterate i = m-1, m-2, ..., 0.
	# We'll use a register to hold i.
	movq	%r12, %rbx		# rbx = i (current row)
	decq	%rbx			# i = m-1

.Louter_start:
	cmpq	$-1, %rbx
	jl	.Lend		# if i < 0, done

	# For this row i (in rbx), we compute B_new[i][j] for all j in [0, n).
	# acc[j] = B[i*n + j]
	# Then for k = i+1 to m-1:
	#   acc[j] += A[k*m + i] * B[k*n + j]
	# Then B[i*n + j] = alpha * acc[j]

	# We process j from 0 to n-1.
	movq	$0, %r8		# r8 = j

	# Load alpha into xmm0 for this row? We can load it once per row or per element.
	# Let's load it once per row.
	vmovsd	(%rsp), %xmm0	# xmm0 = alpha

.Lj_loop:
	cmpq	%r13, %r8
	je	.Lnext_row

	# j = r8
	# Compute acc = B[i*n + j]
	movq	%r13, %r9		# r9 = n
	imulq	%rbx, %r9		# r9 = i * n
	addq	%r8, %r9		# r9 = i * n + j
	shlq	$3, %r9		# r9 *= 8
	leaq	(%r15, %r9), %r9	# r9 = &B[i][j]

	vmovsd	(%r9), %xmm1		# xmm1 = B[i][j] = acc

	# Inner loop: k from i+1 to m-1
	movq	%rbx, %r11
	addq	$1, %r11		# r11 = k = i+1

	# If i+1 >= m, skip inner loop
	cmpq	%r12, %r11
	je	.Lmultiply_by_alpha
	jg	.Lmultiply_by_alpha	# should not happen, but safe

.Lk_loop:
	# k = r11
	# Load A[k][i] = A[k*m + i]
	movq	%r12, %r10		# r10 = m
	imulq	%r11, %r10		# r10 = k * m
	addq	%rbx, %r10		# r10 = k * m + i
	shlq	$3, %r10		# r10 *= 8
	leaq	(%r14, %r10), %r10	# r10 = &A[k][i]

	vmovsd	(%r10), %xmm2		# xmm2 = A[k][i]

	# Load B[k][j] = B[k*n + j]
	movq	%r13, %r10		# r10 = n
	imulq	%r11, %r10		# r10 = k * n
	addq	%r8, %r10		# r10 = k * n + j
	shlq	$3, %r10		# r10 *= 8
	leaq	(%r15, %r10), %r10	# r10 = &B[k][j]

	vmovsd	(%r10), %xmm3		# xmm3 = B[k][j]

	# acc += A[k][i] * B[k][j]
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1

	# Increment k
	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Lk_loop

.Lmultiply_by_alpha:
	# acc *= alpha
	vmulsd	%xmm0, %xmm1, %xmm1

	# Store back to B[i][j]
	vmovsd	%xmm1, (%r9)

	# Next j
	addq	$1, %r8
	jmp	.Lj_loop

.Lnext_row:
	# Decrement i
	decq	%rbx
	jmp	.Louter_start

.Lend:
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size trmm, .-trmm
