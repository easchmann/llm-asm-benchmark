	.text
	.globl trmm
	.type trmm, @function
trmm:
	# Save callee-saved registers
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbx

	# Args:
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rcx = A (row-major m x m)
	# r8  = B (row-major m x n)
	#
	# B = alpha * A^T * B
	#
	# C = A^T (upper triangular, unit diagonal missing)
	# C = A^T * B
	#
	# We compute the result in-place in B.
	#
	# Let's compute C(i, j) = sum_k A(k, i) * B(k, j).
	# Since A is unit lower triangular, A(k, i) = 0 for k < i, A(i, i) = 1,
	# and A(k, i) is stored in A[k*m + i] for k > i (strictly lower part).
	#
	# C(i, j) = B(i, j) + sum_{k=i+1}^{m-1} A(k, i) * B(k, j)
	#
	# This is a triangular matrix-matrix multiplication. We can do this
	# in-place if we process rows i from 0 to m-1. But we need B(k, j) for
	# k > i, which are still the original input values, because we haven't
	# yet written row k, j (we only write rows when we finish i = k).
	#
	# Wait: we write result row i into row i of B. But row k (k > i) is
	# still the original value because we haven't processed row k yet.
	#
	# So we can do this in-place: process i from 0 to m-1:
	#   For row i:
	#     C(i, j) = B(i, j) + sum_{k=i+1}^{m-1} A(k, i) * B_orig(k, j)
	#
	# But we need B_orig (k, j) for k > i. Since we've only written rows
	# 0..i, rows i+1..m-1 are still B_orig. So we need to be careful
	# to use the original row k, j if we've already written to it.
	#
	# The trick: process rows in order i = 0, 1, ..., m-1. After processing
	# row i, we can overwrite row i. But rows later are untouched.
	#
	# So the update is:
	#   C(i, j) = B(i, j) + sum_{k=i+1}^{m-1} A(k, i) * B_orig(k, j)
	#
	# where B_orig(k, j) = B(k, j) since k > i hasn't been written yet.
	#
	# So we process i = 0 to m-1. For row i, we add:
	#   For each k = i+1 to m-1:
	#     B(i, j) += A(k, i) * B(k, j), for all j
	# 
	# But note: k > i means row k of B is untouched.
	#
	# So we can vectorize: for each (i, k) pair with k > i, do a vector add.
	#
	# For performance, we loop:
	#   for i = 0 to m-1:
	#     for k = i+1 to m-1:
	#       a = alpha * A(k, i)
	#       for j = 0 to n-1:
	#         B(i, j) += a * B(k, j)
	#
	# But this is O(m^2 n). We can do better by vectorizing over j.
	#
	# However, we must be careful with alpha: B = alpha * A^T * B. We can
	# apply alpha to the diagonal part (B(i, j) initially * alpha) and
	# accumulate the off-diagonal parts with alpha * A(k, i).
	#
	# Actually: C(i, j) = sum_k A(k, i) * B(k, j) = B(i, j) + sum_{k>i} A(k,i) * B(k,j)
	# Then result = alpha * C, so:
	#   result(i, j) = alpha * B(i, j) + alpha * sum_{k>i} A(k,i) * B(k,j)
	#
	# We can do:
	#   For each i:
	#     row_i_val = alpha * B(i, shift)
	#     for k = i+1 to m-1:
	#       row_i_val += (alpha * A(k, i)) * B(k, shift)
	#     store row_i_val to B(i, shift)
	#
	# This is O(m^2 n) but correct.
	#
	# For better cache behavior, let's process columns in blocks.

	movq %rdi, %r12		# r12 = m
	movq %rsi, %r13		# r13 = n
	movq %rcx, %r14		# r14 = A
	movq %r8, %r15		# r15 = B

	# Store alpha on stack for later use (vectorized)
	vmovsd %xmm0, -8(%rsp)
	vunpcklpd %xmm0, %xmm0, %xmm0	# xmm0 = (alpha, alpha)
	vinsertf128 $1, %xmm0, %ymm0, %ymm0	# ymm0 = alpha broadcast to 4 lanes
	# We'll store alpha broadcast in memory
	subq $32, %rsp
	vmovupd %ymm0, (%rsp)
	vmovsd -40(%rsp), %xmm0		# keep scalar alpha
	vzeroupper
	# Note: after subq $32, original -8 is now at 24(%rsp)
	# Actually, let me redo this more carefully.
	addq $32, %rsp

	# Let's restart the alpha setup cleanly
	# Reserve 64 bytes of stack space
	subq $64, %rsp
	vmovsd %xmm0, 0(%rsp)		# scalar alpha
	vunpcklpd %xmm0, %xmm0, %xmm1	# (a, a)
	vinsertf128 $1, %xmm1, %ymm1, %ymm1
	vmovupd %ymm1, 32(%rsp)		# ymm alpha broadcast

	# Main loops
	# for i = 0 to m-1:
	#   for k = i+1 to m-1:
	#     a = alpha * A(k, i)
	#     for j = 0 to n-1 step 8:
	#       B(i, j..j+7) += a * B(k, j..j+7)
	#
	# But this is O(m^2 n) with a row-oriented access. Let's think about
	# vectorizing over j.

	xorq %rbx, %rbx		# i = 0
.Louter_i:
	cmpq %r12, %rbx
	jge .Ldone_i

	# Load alpha * B(i, j) into accumulator row.
	# Compute row_i_base = B + i * n * 8
	movq %rbx, %rax
	imulq %r13, %rax	# rax = i * n
	leaq (%r15, %rax, 8), %r9	# r9 = &B[i][0]

	# First, multiply B(i, :) by alpha and write back immediately.
	# We'll load B(i, j), multiply by alpha, store back. Then accumulate.
	movq %r13, %r8		# j count = n
	movq %r9, %rcx		# pointer to current row element
	movsd 0(%rsp), %xmm1	# alpha scalar
	vbroadcastsd %xmm1, %ymm2
.Lscale_j:
	cmpq $8, %r8
	jl .Lscale_tail
	vmovupd (%rcx), %ymm3
	vmulpd %ymm2, %ymm3, %ymm3
	vmovupd %ymm3, (%rcx)
	addq $64, %rcx
	subq $8, %r8
	jmp .Lscale_j
.Lscale_tail:
	testq %r8, %r8
	jz .Lscale_done
	movsd (%rcx), %xmm3
	mulsd %xmm1, %xmm3
	movsd %xmm3, (%rcx)
	addq $8, %rcx
	subq $1, %r8
	jmp .Lscale_tail
.Lscale_done:

	# Now accumulate: for k = i+1 to m-1:
	#   a = alpha * A(k, i)
	#   for j = 0 to n-1:
	#     B(i, j) += a * B(k, j)
	#
	# Note: B(k, j) is still original (since k > i).
	leaq 1(%rbx), %r10	# k starts at i+1
.Linner_k:
	cmpq %r12, %r10
	jge .Ldone_k

	# Load A(k, i): offset = k * m + i
	movq %r10, %rax
	imulq %r12, %rax	# k * m
	addq %rbx, %rax		# + i
	movsd (%r14, %rax, 8), %xmm1	# A(k, i)
	mulsd 0(%rsp), %xmm1		# alpha * A(k, i)
	vbroadcastsd %xmm1, %ymm2

	# row k pointer
	movq %r10, %rax
	imulq %r13, %rax	# k * n
	leaq (%r15, %rax, 8), %rdx	# rdx = &B[k][0]

	# Accumulate across j
	movq %r13, %r8
	movq %r9, %rcx
.Lacc_j:
	cmpq $8, %r8
	jl .Lacc_tail
	vmovupd (%rcx), %ymm3
	vmovupd (%rdx), %ymm4
	vfmadd231pd %ymm4, %ymm2, %ymm3
	vmovupd %ymm3, (%rcx)
	addq $64, %rcx
	addq $64, %rdx
	subq $8, %r8
	jmp .Lacc_j
.Lacc_tail:
	testq %r8, %r8
	jz .Lacc_done
	movsd (%rcx), %xmm3
	movsd (%rdx), %xmm4
	vfmadd231sd %xmm4, %xmm1, %xmm3
	movsd %xmm3, (%rcx)
	addq $8, %rcx
	addq $8, %rdx
	subq $1, %r8
	jmp .Lacc_tail
.Lacc_done:

	incq %r10
	jmp .Linner_k
.Ldone_k:

	incq %rbx
	jmp .Louter_i
.Ldone_i:

	vzeroupper

	addq $64, %rsp

	popq %rbx
	popq %r15
	popq %r14
	popq %r13
	popq %r12

	ret
	.size trmm, .-trmm
