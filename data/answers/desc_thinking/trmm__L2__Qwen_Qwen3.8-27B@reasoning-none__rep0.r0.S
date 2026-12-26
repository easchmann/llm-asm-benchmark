	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# %rdi = m
	# %rsi = n
	# %rdx = alpha (as a double passed in memory? No, System V: double is passed in %xmm0)
	# Wait, let me check System V ABI for double arguments.
	# First 8 integer/pointer args in: rdi, rsi, rdx, rcx, r8, r9
	# Float/Double args in: xmm0, xmm1, xmm2, xmm3, ...
	# So the signature is:
	#   long m       -> %rdi
	#   long n       -> %rsi
	#   double alpha -> %xmm0
	#   const double *A -> %rdx
	#   double *B    -> %rcx

	# Save callee-saved registers
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Arguments:
	# m = %rdi
	# n = %rsi
	# alpha = %xmm0
	# A = %rdx
	# B = %rcx

	mov	%rdi, %r12		# r12 = m
	mov	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A pointer
	movq	%rcx, %r15		# r15 = B pointer
	movsd	%xmm0, %xmm1	# xmm1 = alpha (save it)

	# We need to compute: B = alpha * A^T * B
	# A is unit lower triangular, m x m
	# B is m x n
	# A^T is upper triangular with ones on diagonal
	# 
	# Result[i][j] = alpha * sum_{k=0}^{i} A^T[i][k] * B[k][j]
	# A^T[i][k] = A[k][i] if k <= i (since A is lower triangular)
	#            = 0 if k > i
	# A[k][i] = 1 if k == i, else stored value if k > i... wait
	# A is lower triangular: A[k][i] is non-zero only if k >= i
	# So A^T[i][k] = A[k][i] is non-zero only if k >= i, i.e., k >= i
	# But we sum over k from 0 to i, so A^T[i][k] = A[k][i]
	# For k < i: A[k][i] - since A is lower triangular, A[k][i] is non-zero only if k >= i. So for k < i, A[k][i] = 0 (upper triangular part of A is zero/ignored).
	# Wait, A is unit LOWER triangular. So A has ones on diagonal and non-zero below diagonal.
	# A[k][i] for k < i: this is above the diagonal, so it's 0.
	# A[k][i] for k = i: this is diagonal, so it's 1.
	# A[k][i] for k > i: this is below diagonal, so it's the stored value.
	#
	# A^T[i][k] = A[k][i]:
	#   k < i: A[k][i] = 0 (above diagonal of A)
	#   k = i: A[k][i] = 1
	#   k > i: A[k][i] = stored value (but k goes up to i, so this case doesn't arise in the sum)
	#
	# Wait, the sum is over k from 0 to i (since A^T is upper triangular, A^T[i][k] = 0 for k > i).
	# So Result[i][j] = alpha * (sum_{k=0}^{i-1} A^T[i][k] * B[k][j] + A^T[i][i] * B[i][j])
	# = alpha * (sum_{k=0}^{i-1} A[k][i] * B[k][j] + 1 * B[i][j])
	#
	# But for k < i, A[k][i] is above the diagonal of A (row k, col i, k < i means row < col, which is upper triangular part of A). Since A is lower triangular, A[k][i] = 0 for k < i.
	#
	# So Result[i][j] = alpha * B[i][j]
	#
	# Wait, that can't be right. Let me re-read the problem.
	#
	# "A is unit lower triangular: its diagonal is taken to be 1 and only the entries below the diagonal (k > i for element (k, i)) are used"
	#
	# So element (k, i) of A: if k > i, it's stored. If k = i, it's 1. If k < i, it's not used (treated as 0).
	#
	# A^T[i][k] = A[k][i]
	# For the sum sum_{k=0}^{m-1} A^T[i][k] * B[k][j]:
	#   A^T[i][k] = A[k][i]
	#   A[k][i] is non-zero only when k >= i (since A is lower triangular)
	#   So k ranges from i to m-1 in the sum
	#   
	#   Result[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
	#   
	#   But A[i][i] = 1, and for k > i, A[k][i] is the stored value.
	#   
	#   So Result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
	#
	# This is a lower-triangular operation. We process i from m-1 down to 0, or from 0 up to m-1.
	# Since Result[i][j] depends on B[k][j] for k >= i, we should process i from m-1 down to 0
	# (i.e., start from the last row and go up), so that when we process row i, rows i+1, i+2, ... have already been updated.
	#
	# Actually wait: Result[i][j] uses B[k][j] for k from i to m-1. If we update B in place, and we process i from m-1 down to 0, then when we compute Result[i][j], B[k][j] for k > i has already been overwritten with Result[k][j]. But we need the original B[k][j] values!
	#
	# Hmm, but the problem says "B is input and output: it is overwritten with the result." So we need to be careful about in-place computation.
	#
	# Result[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_orig[k][j]
	#
	# If we process i from m-1 down to 0:
	#   When i = m-1: Result[m-1][j] = alpha * A[m-1][m-1] * B[m-1][j] = alpha * 1 * B[m-1][j] = alpha * B[m-1][j]. We overwrite B[m-1][j].
	#   When i = m-2: Result[m-2][j] = alpha * (A[m-2][m-2]*B[m-2][j] + A[m-1][m-2]*B[m-1][j]) = alpha * (B[m-2][j] + A[m-1][m-2]*B[m-1][j]). But B[m-1][j] has already been overwritten! We need the original value.
	#
	# So we can't do in-place from bottom to top directly. We need to either:
	# 1. Process from top to bottom (i from 0 to m-1): Result[0][j] only depends on B[0][j] (since the sum is k=0 to 0). Then Result[1][j] depends on B[0][j] and B[1][j]. But B[0][j] has been overwritten. So this doesn't work either.
	#
	# Actually, let me reconsider. Result[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_orig[k][j].
	# The original B values are needed. Since A[k][i] = 0 for k < i, and A[i][i] = 1:
	#   Result[i][j] = alpha * B_orig[i][j] + alpha * sum_{k=i+1}^{m-1} A[k][i] * B_orig[k][j]
	#
	# If we process i from m-1 down to 0, and at step i, B[k][j] for k > i contains Result[k][j], not B_orig[k][j].
	#
	# So we need a different approach. Let's think again.
	#
	# B_result = alpha * A^T * B_orig
	# 
	# This is equivalent to: for each column j of B:
	#   b_result[:,j] = alpha * A^T * b_orig[:,j]
	#
	# A^T is upper triangular. Multiplying an upper triangular matrix by a vector can be done from top to bottom if we work with the transpose, or...
	#
	# Actually, let's think of it differently. Let C = A^T * B. Then C = B_final / alpha.
	# C[i][j] = sum_{k=0}^{m-1} A^T[i][k] * B[k][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
	#
	# This is the same as: for each i, C[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j].
	#
	# We can compute this in-place if we go from i = m-1 down to 0:
	#   At i = m-1: C[m-1][j] = A[m-1][m-1] * B[m-1][j] = B[m-1][j]. We can overwrite B[m-1][j] with C[m-1][j].
	#   At i = m-2: C[m-2][j] = A[m-2][m-2]*B[m-2][j] + A[m-1][m-2]*B[m-1][j]. But B[m-1][j] is now C[m-1][j], not the original.
	#
	# So this doesn't work for in-place.
	#
	# Alternative: process from i = 0 to m-1:
	#   At i = 0: C[0][j] = A[0][0]*B[0][j] = B[0][j]. Overwrite B[0][j].
	#   At i = 1: C[1][j] = A[1][1]*B[1][j] + A[0][1]*B[0][j]. But A[0][1] = 0 (above diagonal). So C[1][j] = B[1][j]. Overwrite B[1][j].
	#   At i = 2: C[2][j] = A[2][2]*B[2][j] + A[1][2]*B[1][j] + A[0][2]*B[0][j]. A[1][2]=0, A[0][2]=0. So C[2][j] = B[2][j].
	#
	# Wait, I'm confusing myself. Let me re-examine.
	#
	# A is lower triangular. So A[k][i] is non-zero only if k >= i.
	# A^T[i][k] = A[k][i].
	# C[i][j] = sum_{k=0}^{m-1} A^T[i][k] * B[k][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j].
	#
	# The terms involve B[k][j] for k >= i. If I process i from 0 to m-1 (top to bottom), when I compute C[i][j], I need B[k][j] for k >= i. The B[k][j] for k > i haven't been overwritten yet (since I'm going top to bottom). But B[i][j] itself - is it needed? Yes, and it hasn't been overwritten yet either (I'm at row i now).
	#
	# Wait, no. If I go top to bottom, when I'm at row i, rows 0, 1, ..., i-1 have been overwritten. Rows i, i+1, ..., m-1 still have original values.
	# C[i][j] = sum_{k=i}^{m-1} A[k][i] * B_orig[k][j].
	# B_orig[k][j] for k >= i: these are the current values of B[k][j] since they haven't been overwritten yet!
	# So I can compute C[i][j] using the current B[k][j] for k >= i, which are still the original values.
	#
	# So processing from i = 0 to m-1 works!
	#
	# For each i from 0 to m-1:
	#   For each j from 0 to n-1:
	#     C[i][j] = B[i][j]  (since A[i][i] = 1, this is the k=i term)
	#     For k from i+1 to m-1:
	#       C[i][j] += A[k][i] * B[k][j]
	#   B[i][j] = alpha * C[i][j]  (for all j)
	#
	# Or equivalently:
	#   For each i from 0 to m-1:
	#     For each j from 0 to n-1:
	#       temp = B[i][j]
	#       For k from i+1 to m-1:
	#         temp += A[k][i] * B[k][j]
	#       B[i][j] = alpha * temp
	#
	# This is O(m^2 * n) which is fine.
	#
	# Let me now write the assembly.
	#
	# m = %r12, n = %r13, alpha = %xmm1, A = %r14, B = %r15
	#
	# Outer loop: i from 0 to m-1
	#   Inner loop: j from 0 to n-1
	#     temp = B[i][j]
	#     k loop: k from i+1 to m-1
	#       temp += A[k][i] * B[k][j]
	#     B[i][j] = alpha * temp

	# Let me use a cleaner loop structure.
	# I'll use rdi for i, rsi for j, rdx for k (but need to be careful with clobbering)

	# Actually, let me use different registers to avoid conflicts.
	# r12 = m, r13 = n, r14 = A, r15 = B, xmm1 = alpha
	# I'll use rax, rbx, rcx, rdx, r8, r9 for loop variables and pointers

	# Let me restart with a clean structure.

	# Restore alpha to xmm0 for convenience
	# Actually, I'll keep alpha in xmm1.

	# Outer loop: i from 0 to m-1
	mov	$0, %rax		# rax = i
.Louter:
	cmp	%r12, %rax		# i >= m?
	jge	.Ldone

	# For this i, we need to process all j from 0 to n-1
	# B[i][j] is at B + i*n + j
	# A[k][i] is at A + k*m + i

	# Precompute B row i pointer
	# B_row_i = B + i * n
	mov	%rax, %rbx
	imul	%r13, %rbx		# rbx = i * n
	add	%r15, %rbx		# rbx = &B[i][0]

	# j loop
	mov	$0, %rcx		# rcx = j
.Linner:
	cmp	%r13, %rcx		# j >= n?
	jge	.Lnext_i

	# B[i][j] is at rbx + j*8
	lea	(%rbx, %rcx, 8), %rdx	# rdx = &B[i][j]
	movsd	(%rdx), %xmm2		# xmm2 = B[i][j] = temp

	# k loop: k from i+1 to m-1
	mov	%rax, %r8
	inc	%r8			# r8 = i+1 = k
.Lk_loop:
	cmp	%r12, %r8		# k >= m?
	jge	.Lafter_k

	# A[k][i] is at A + k*m + i
	# A_ptr = A + k*m + i
	mov	%r8, %r9
	imul	%r12, %r9		# r9 = k * m
	add	%rax, %r9		# r9 = k*m + i
	add	%r14, %r9		# r9 = &A[k][i]
	movsd	(%r9), %xmm3		# xmm3 = A[k][i]

	# B[k][j] is at B + k*n + j
	mov	%r8, %r11		# Can't use r11? Let me use r10
	# Actually, I didn't save r10. Let me use a different register.
	# I'll use r10 but need to save it.

	# Hmm, I've been using r11? No, I haven't saved r10 or r11.
	# Let me be more careful. I'll save r10 and r11 too.

	# For now, let me just use a different approach. I'll compute B[k][j] address.
	# B[k][j] = B + k*n + j
	# I have r8 = k, r13 = n, rcx = j
	mov	%r8, %r10
	imul	%r13, %r10		# r10 = k * n
	add	%rcx, %r10		# r10 = k*n + j
	add	%r15, %r10		# r10 = &B[k][j]
	movsd	(%r10), %xmm4		# xmm4 = B[k][j]

	mulsd	%xmm4, %xmm3		# xmm3 = A[k][i] * B[k][j]
	addsd	%xmm3, %xmm2		# xmm2 += A[k][i] * B[k][j]

	inc	%r8			# k++
	jmp	.Lk_loop

.Lafter_k:
	mulsd	%xmm1, %xmm2		# xmm2 = alpha * temp
	movsd	%xmm2, (%rdx)		# B[i][j] = xmm2

	inc	%rcx			# j++
	jmp	.Linner

.Lnext_i:
	inc	%rax			# i++
	jmp	.Louter

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
