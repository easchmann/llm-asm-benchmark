	.text
	.globl cholesky
	.type cholesky, @function
cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	pushq	%r8
	pushq	%r9
	movq	%rsp, %rbp
	# %rdi = n, %rsi = A
	movq	%rdi, %r12
	movq	%rsi, %r13

	# Check n >= 1
	cmpl	$0, %r12
	je	.Lreturn_zero

	# Check A[0] > 0
	movsd	(%r13), %xmm0
	ucomisd	$0.0, %xmm0
	jae	.Lfail_0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r13)

	# Loop over i from 1 to n-1
	xorl	%r14d, %r14d	# i = 0
.Louter:
	addq	$1, %r14
	cmpq	%r12, %r14
	jge	.Ldone

	# i = %r14
	# Compute base of row i: &A[i][0] = r13 + i*n
	movq	%r14, %rax
	imulq	%r12, %rax
	addq	%r13, %rax	# %rax = &A[i][0]
	movq	%rax, %r15	# %r15 = &A[i][0]

	# Compute the inner products for j = 0 to i-1 first,
	# then handle the diagonal j = i.

	xorl	%r8d, %r8d	# j = 0
.Linner_j:
	# For each j from 0 to i-1:
	#   sum = sum_{k=0}^{j-1} L[i][k]*L[j][k]
	#   L[i][j] = (A[i][j] - sum) / L[j][j]

	cmpl	%r14d, %r8d
	jge	.Ldiag

	# j < i: compute L[i][j]
	# sum = 0
	pxor	%xmm1, %xmm1
	xorl	%r9d, %r9d	# k = 0
.Linner_k:
	cmpl	%r8d, %r9d
	jge	.Lno_sum
	# k < j
	# A[i][k] is at r15 + k*8
	# A[j][k] is at r13 + j*n + k*8
	movq	%r9, %rax
	shlq	$3, %rax
	movsd	(%r15, %rax), %xmm2	# L[i][k]
	# Compute &A[j][k]
	movq	%r8, %rbx
	imulq	%r12, %rbx
	addq	%r13, %rbx
	addq	%rax, %rbx		# %rbx = &A[j][k]
	movsd	(%rbx), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	incq	%r9
	jmp	.Linner_k
.Lno_sum:
	# Now compute L[i][j] = (A[i][j] - sum) / L[j][j]
	# A[i][j] is at r15 + j*8
	movq	%r8, %rax
	shlq	$3, %rax
	movsd	(%r15, %rax), %xmm2
	subsd	%xmm1, %xmm2	# A[i][j] - sum
	# L[j][j] is at A[j*n + j]
	movq	%r8, %rbx
	imulq	%r12, %rbx
	addq	%rbx, %rbx		# j*(2n)?? No, j*n + j = j*(n+1)
	# Actually: offset = j*n + j
	movq	%r8, %rbx
	imulq	%r12, %rbx
	addq	%r8, %rbx		# rbx = j*(n+1)
	addq	%r13, %rbx
	movsd	(%rbx), %xmm3
	divsd	%xmm3, %xmm2
	movsd	%xmm2, (%r15, %rax)	# store L[i][j]
	incq	%r8
	jmp	.Linner_j

.Ldiag:
	# j == i: compute diagonal
	# sum = sum_{k=0}^{i-1} L[i][k]^2
	pxor	%xmm1, %xmm1
	xorl	%r9d, %r9d
.Ldiag_k:
	cmpl	%r14d, %r9d
	jge	.Ldiag_no_sum
	# k < i
	movq	%r9, %rax
	shlq	$3, %rax
	movsd	(%r15, %rax), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	incq	%r9
	jmp	.Ldiag_k
.Ldiag_no_sum:
	# val = A[i][i] - sum
	movq	%r14, %rax
	shlq	$3, %rax
	movsd	(%r15, %rax), %xmm2
	subsd	%xmm1, %xmm2	# %xmm2 = A[i][i] - sum
	# Check if val > 0
	ucomisd	$0.0, %xmm2
	jae	.Lfail_i
	sqrtsd	%xmm2, %xmm2
	movsd	%xmm2, (%r15, %rax)
	jmp	.Louter

.Lfail_0:
	movl	$1, %eax
	jmp	.Lepilogue

.Lfail_i:
	leaq	(%r14, $1), %eax
	jmp	.Lepilogue

.Ldone:
	xorl	%eax, %eax

.Lreturn_zero:
	xorl	%eax, %eax

.Lepilogue:
	popq	%r9
	popq	%r8
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size cholesky, .-cholesky
