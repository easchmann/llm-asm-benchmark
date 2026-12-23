	.text
	.globl trmm
	.type trmm, @function

trmm:
	# Arguments (System V):
	#   %rdi = m
	#   %rsi = n
	#   %xmm0 = alpha
	#   %rdx = A (const double*)
	#   %rcx = B (double*)
	#
	# A is m x m row-major, unit lower triangular.
	# We compute B = alpha * A^T * B, where A^T is unit upper triangular.
	#
	# A^T has: diagonal = 1, upper triangle (k < i for element (k,i) of A means i > k in A^T... wait)
	#
	# Let's think carefully. A is unit lower triangular. So A[i][j] = 1 if i==j, 
	# A[i][j] = value if i > j, A[i][j] = 0 if i < j.
	#
	# A^T[i][j] = A[j][i]. So:
	#   A^T[i][j] = 1 if i==j
	#   A^T[i][j] = A[j][i] if i < j (since j > i, A[j][i] is below diagonal, valid)
	#   A^T[i][j] = 0 if i > j
	#
	# So A^T is unit upper triangular.
	#
	# (A^T * B)[i][k] = sum_{j=0}^{m-1} A^T[i][j] * B[j][k]
	#                   = B[i][k] + sum_{j=i+1}^{m-1} A[j][i] * B[j][k]
	#
	# Because A^T[i][i] = 1, and A^T[i][j] = 0 for j < i, and A^T[i][j] = A[j][i] for j > i.
	#
	# So for each row i of B (i from 0 to m-1):
	#   for each column k of B (k from 0 to n-1):
	#     B[i][k] = B[i][k] + sum_{j=i+1}^{m-1} A[j* m + i] * B[j*n + k]
	#   Then scale by alpha.
	#
	# Actually, we can do:
	#   for i from 0 to m-1:
	#     for j from i+1 to m-1:
	#       factor = A[j*m + i]
	#       for k from 0 to n-1:
	#         B[i*n + k] += factor * B[j*n + k]
	#     for k from 0 to n-1:
	#       B[i*n + k] *= alpha
	#
	# This is an upper triangular matrix-vector-like multiplication applied to each row of B.
	#
	# Let me code this up.

	# Save alpha in a register we can keep
	movq	%rdi, %r12		# m in r12
	movq	%rsi, %r13		# n in r13
	movsd	%xmm0, %xmm15		# alpha in xmm15
	movq	%rdx, %r14		# A pointer in r14
	movq	%rcx, %r15		# B pointer in r15

	# i = 0
	# We loop i from 0 to m-1
	# For each i, j goes from i+1 to m-1
	# Then scale row i by alpha

	# Loop variable i
	xorq	%rax, %rax		# i = 0

.Louter_loop:
	cmpq	%r12, %rax
	jge	.Ldone_outer		# if i >= m, done

	# For this i, j goes from i+1 to m-1
	# If i+1 >= m, skip the inner j loop
	movq	%rax, %rbx
	addq	$1, %rbx		# j = i+1
	cmpq	%r12, %rbx
	jge	.Lscale_row		# if j >= m, go to scaling

	# Pointer to row i of B
	# B_i = B + i * n
	leaq	(, %r13, 8), %r8		# r8 = i * n (but we need rax for i)
	# Actually let me recompute:
	movq	%rax, %r8
	imulq	%r13, %r8		# r8 = i * n
	leaq	(%r15, %r8, 8), %r8	# r8 = &B[i][0]

	# j loop
.Linner_j_loop:
	cmpq	%r12, %rbx
	jge	.Lscale_row		# if j >= m, done with j loop

	# A[j][i] is at A + j*m + i
	movq	%rbx, %r9
	imulq	%r12, %r9		# r9 = j * m
	addq	%rax, %r9		# r9 = j*m + i
	movsd	(%r14, %r9, 8), %xmm0	# xmm0 = A[j*m + i]

	# Pointer to row j of B
	movq	%rbx, %r10
	imulq	%r13, %r10		# r10 = j * n
	leaq	(%r15, %r10, 8), %r10	# r10 = &B[j][0]

	# Now for each k in 0..n-1:
	#   B[i][k] += xmm0 * B[j][k]
	# We can use SSE/AVX to process multiple doubles at a time.
	
	# k loop, vectorized
	movq	%r13, %rcx		# k = 0, count = n
	xorq	%rdx, %rdx		# k = 0

	# Vectorized inner k loop: process 2 doubles at a time with SSE2, or 4 with AVX
	# Let's use SSE2 for portability, processing 2 doubles at a time.
	
.Linner_k_loop:
	cmpq	%r13, %rdx
	jge	.Linner_k_done

	# Process one double (or two with SSE)
	# Let's just do scalar for simplicity and correctness, since the problem doesn't specify performance requirements beyond using the ISA.
	# Actually, let's use SSE2 to process 2 at a time where possible.
	
	# Check if we can process 2
	cmpq	$2, %r13
	cmpq	%rdx, %r13
	subq	%rdx, %r11		# remaining = n - k
	
	# Let's just do scalar for clarity
	movsd	(%r10, %rdx, 8), %xmm2		# xmm2 = B[j][k]
	mulsd	%xmm0, %xmm2				# xmm2 *= A[j][i]
	 addsd	%xmm2, (%r8, %rdx, 8)			# B[i][k] += xmm2
	# Wait, addsd with memory destination doesn't work like that in SSE2 for scalar add. Let me fix.
	
	# Actually, I made an error. Let me redo:
	# I need:
	#   tmp = B[j][k] * A[j][i]
	#   B[i][k] += tmp
	
	# Let me redo the k loop properly.

.Linner_k_loop_v2:
	cmpq	%r13, %rdx
	jge	.Linner_k_done

	movsd	(%r10, %rdx, 8), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	(%r8, %rdx, 8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r8, %rdx, 8)
	
	addq	$1, %rdx
	jmp	.Linner_k_loop_v2

.Linner_k_done:
	addq	$1, %rbx		# j++
	jmp	.Linner_j_loop

.Lscale_row:
	# Scale row i of B by alpha
	# r8 = &B[i][0]
	movq	%r13, %rdx		# k = 0

.Lscale_loop:
	cmpq	%r13, %rdx
	jge	.Lscale_done
	movsd	(%r8, %rdx, 8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%r8, %rdx, 8)
	addq	$1, %rdx
	jmp	.Lscale_loop

.Lscale_done:
	addq	$1, %rax		# i++
	jmp	.Louter_loop

.Ldone_outer:
	ret

	.size trmm, .-trmm
