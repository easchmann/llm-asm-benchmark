	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	# void trmm(long m, long n, double alpha, const double *A, double *B)
	# System V AMD64 ABI:
	#   m      -> %rdi
	#   n      -> %rsi
	#   alpha  -> %xmm0
	#   A      -> %rdx
	#   B      -> %rcx

	# Save callee-saved registers
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# r12 = m
	mov	%rsi, %r13		# r13 = n
	mov	%rdx, %r14		# r14 = A
	mov	%rcx, %r15		# r15 = B
	movapd	%xmm0, %xmm1	# xmm1 = alpha

	# We compute B = alpha * A^T * B in-place.
	# A is unit lower triangular (m x m).
	# A^T is upper triangular: A^T[i][k] = A[k][i] for k >= i, else 0.
	#   A[i][i] = 1 (unit diagonal)
	#   A[k][i] for k > i: stored value
	#
	# Result[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_orig[k][j]
	#
	# We process i from 0 to m-1 (top to bottom).
	# When computing row i, B[k][j] for k >= i still holds original values
	# (since we've only overwritten rows 0..i-1 so far).
	#
	# For each i:
	#   For each j:
	#     temp = B[i][j]  (this is the k=i term, A[i][i]=1)
	#     For k from i+1 to m-1:
	#       temp += A[k][i] * B[k][j]
	#     B[i][j] = alpha * temp

	# Outer loop: i from 0 to m-1
	mov	$0, %rax
.Louter:
	cmp	%r12, %rax
	jge	.Ldone

	# Compute pointer to B[i][0]
	# B_row_i = B + i * n
	mov	%rax, %rbx
	imul	%r13, %rbx
	add	%r15, %rbx

	# Inner loop: j from 0 to n-1
	mov	$0, %rcx
.Linner:
	cmp	%r13, %rcx
	jge	.Lnext_i

	# Pointer to B[i][j]
	lea	(%rbx, %rcx, 8), %rdx
	movsd	(%rdx), %xmm2		# temp = B[i][j]

	# k loop: k from i+1 to m-1
	mov	%rax, %r8
	inc	%r8			# r8 = i+1
.Lk_loop:
	cmp	%r12, %r8
	jge	.Lafter_k

	# A[k][i] is at A + k*m + i
	mov	%r8, %r9
	imul	%r12, %r9
	add	%rax, %r9
	add	%r14, %r9
	movsd	(%r9), %xmm3		# xmm3 = A[k][i]

	# B[k][j] is at B + k*n + j
	mov	%r8, %r10
	imul	%r13, %r10
	add	%rcx, %r10
	add	%r15, %r10
	movsd	(%r10), %xmm4		# xmm4 = B[k][j]

	mulsd	%xmm4, %xmm3		# xmm3 = A[k][i] * B[k][j]
	addsd	%xmm3, %xmm2		# temp += product

	inc	%r8
	jmp	.Lk_loop

.Lafter_k:
	mulsd	%xmm1, %xmm2		# temp *= alpha
	movsd	%xmm2, (%rdx)		# B[i][j] = temp

	inc	%rcx
	jmp	.Linner

.Lnext_i:
	inc	%rax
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
