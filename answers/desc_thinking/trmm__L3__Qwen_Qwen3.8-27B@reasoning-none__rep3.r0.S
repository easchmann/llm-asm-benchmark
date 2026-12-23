	.text
	.globl trmm
	.type trmm, @function
trmm:
	# System V ABI:
	# arg1 (rdi): m
	# arg2 (rsi): n
	# arg3 (rdx): alpha
	# arg4 (rcx): A
	# arg5 (r8): B

	# Load arguments into callee-saved registers for convenience
	# We'll use:
	# r12 = m
	# r13 = n
	# r14 = A pointer
	# r15 = B pointer
	# xmm0 will hold alpha throughout

	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rcx, %r14		# A
	movq	%r8,  %r15		# B
	movsd	(%rdx), %xmm0		# alpha

	# If m == 0 or n == 0, just return (though problem says at least 1)
	cmpq	$0, %r12
	jle	.Ldone
	cmpq	$0, %r13
	jle	.Ldone

	# We'll do a column-wise approach:
	# For each column j of B (0..n-1):
	#   For each row i of B (0..m-1):
	#     B[i][j] = alpha * sum_{k=0}^{i} A[i][k] * B[k][j]
	#   where A[i][i] = 1, A[i][k] = 0 for k > i
	#
	# This is B_new[:,j] = alpha * A^T * B_old[:,j]
	#
	# Note: A^T is unit upper triangular.
	# (A^T * B_old)_{i,j} = sum_{k=0}^{m-1} A^T[i][k] * B_old[k][j]
	# A^T[i][k] = A[k][i] = 1 if k==i, A[k][i] if k > i, 0 if k < i
	# So (A^T * B_old)_{i,j} = B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j]
	#
	# This is a forward substitution style (upper triangular solve but for multiplication).
	# Actually this is just matrix-vector multiplication where A^T is upper triangular.
	# We can compute row by row from bottom to top? No, each row i depends on rows k > i of B_old.
	# So we must read B_old before overwriting. Since we overwrite B in-place, we need to be careful.
	#
	# Option: process each column, and for each column, compute new values for all rows
	# then write them back. But we can also do it in a way that doesn't overwrite until needed.
	#
	# Since row i of the result depends on rows i..m-1 of the input B, if we process rows
	# from bottom (i = m-1) down to 0, then when computing row i, rows i+1..m-1 have
	# already been overwritten. But we need the OLD values of B[k][j] for k > i.
	#
	# So in-place is tricky. Let's think again:
	# B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j])
	#
	# If we go from i = m-1 down to 0, then B[k][j] for k > i has been overwritten with B_new[k][j].
	# But we need B_old[k][j].
	#
	# Alternative: go from i = 0 up to m-1. Then when computing B_new[i][j], we need
	# B_old[k][j] for k > i, which haven't been overwritten yet (since we're going up).
	# But B_old[i][j] is still there. So this works!
	#
	# Wait: B_new[i][j] uses B_old[i][j] and B_old[k][j] for k > i.
	# If we compute i = 0 first, we read B[0][j], B[1][j], ..., B[m-1][j].
	# Then we write B_new[0][j].
	# Then compute i = 1: we read B[1][j], B[2][j], ..., B[m-1][j]. These are still old values.
	# Write B_new[1][j].
	# And so on.
	#
	# Yes! Processing rows from 0 to m-1 works for in-place update.
	
	# For each column j:
	#   For each row i from 0 to m-1:
	#     B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	
.Louter_loop:
	movq	$0, %r10		# j = 0
	cmpq	%r13, %r10
	jge	.Ldone		# if j >= n, done

.Linner_loop_start:
	# j is in %r10
	movq	$0, %r11		# i = 0
	cmpq	%r12, %r11
	jge	.Lnext_col	# if i >= m, done with this column

.Linner_loop:
	# Compute B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	# B[i][j] is at B + i*n + j
	# B[k][j] is at B + k*n + j
	# A[k][i] is at A + k*m + i
	
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n
	addq	%r10, %rax		# rax = i * n + j
	leaq	(%r15, %rax, 1), %rax  # rax = &B[i][j]
	
	# Start with B[i][j]
	movsd	(%rax), %xmm1		# xmm1 = B[i][j]
	
	# Now add sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
	movq	%r11, %rbx
	addq	$1, %rbx		# k = i+1
	cmpq	%r12, %rbx
	jge	.Lcompute_row_done  # if k >= m, no terms to add

.Lsum_loop:
	# k is in %rbx
	# A[k][i] is at A + k*m + i
	movq	%rbx, %rcx
	imulq	%r12, %rcx		# rcx = k * m
	addq	%r11, %rcx		# rcx = k * m + i
	leaq	(%r14, %rcx, 1), %rcx  # rcx = &A[k][i]
	movsd	(%rcx), %xmm2		# xmm2 = A[k][i]
	
	# B[k][j] is at B + k*n + j
	movq	%rbx, %rax
	imulq	%r13, %rax		# rax = k * n
	addq	%r10, %rax		# rax = k * n + j
	leaq	(%r15, %rax, 1), %rax  # rax = &B[k][j]
	movsd	(%rax), %xmm3		# xmm3 = B[k][j]
	
	mulsd	%xmm3, %xmm2		# xmm2 = A[k][i] * B[k][j]
	addsd	%xmm2, %xmm1		# xmm1 += A[k][i] * B[k][j]
	
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lsum_loop

.Lcompute_row_done:
	# Multiply by alpha
	mulsd	%xmm0, %xmm1		# xmm1 = alpha * (sum)
	
	# Store back to B[i][j]
	# rax was overwritten, recompute B[i][j]
	movq	%r11, %rax
	imulq	%r13, %rax		# rax = i * n
	addq	%r10, %rax		# rax = i * n + j
	leaq	(%r15, %rax, 1), %rax  # rax = &B[i][j]
	movsd	%xmm1, (%rax)
	
	# Next row i
	addq	$1, %r11
	cmpq	%r12, %r11
	jl	.Linner_loop

.Lnext_col:
	addq	$1, %r10
	cmpq	%r13, %r10
	jl	.Linner_loop_start

.Ldone:
	ret
	.size trmm, .-trmm

	.section .note.GNU-stack,"",@progbits
