	.file	"cholesky.S"
	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n, rsi = A
# Register use:
#   r14 = n, r15 = A, r11 = row stride in bytes (n*8)
#   rbx = j (column), r12 = i (row), r13 = k (inner index)
#   r8  = &A[j][0], r10 = &A[i][0], r9 = &A[j][j]
#   xmm8 = sqrt(d) = A[j][j] after the diagonal update
#   xmm0 = running sum, xmm1 = temporary

cholesky:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r14		# n
	movq	%rsi, %r15		# A
	movq	%r14, %r11
	shlq	$3, %r11		# row stride in bytes

	xorq	%rbx, %rbx		# j = 0
.Lcol:
	cmpq	%r14, %rbx
	jge	.Ldone

	# r8 = &A[j][0]
	movq	%rbx, %rax
	imulq	%r14, %rax
	leaq	(%r15,%rax,8), %r8

	# s = sum_{k<j} A[j][k]^2
	xorpd	%xmm0, %xmm0
	xorq	%r13, %r13
.Lsum_jj:
	cmpq	%rbx, %r13
	jge	.Lsum_jj_done
	movsd	(%r8,%r13,8), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%r13
	jmp	.Lsum_jj
.Lsum_jj_done:

	# d = A[j][j] - s
	leaq	(%r8,%rbx,8), %r9	# &A[j][j]
	movsd	(%r9), %xmm1
	subsd	%xmm0, %xmm1
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1		# compare d with 0.0
	ja	.Lpos			# taken only if d > 0 (NaN fails)
	leaq	1(%rbx), %rax		# return j + 1
	jmp	.Lret

.Lpos:
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, (%r9)		# A[j][j] = sqrt(d)
	movapd	%xmm1, %xmm8		# keep ljj for the column below

	# r12 = i = j + 1, r10 = &A[i][0]
	leaq	1(%rbx), %r12
	movq	%r12, %rax
	imulq	%r14, %rax
	leaq	(%r15,%rax,8), %r10

.Lrow:
	cmpq	%r14, %r12
	jge	.Lcolnext

	# s = sum_{k<j} A[i][k] * A[j][k]
	xorpd	%xmm0, %xmm0
	xorq	%r13, %r13
.Lsum_ij:
	cmpq	%rbx, %r13
	jge	.Lsum_ij_done
	movsd	(%r10,%r13,8), %xmm1
	mulsd	(%r8,%r13,8), %xmm1
	addsd	%xmm1, %xmm0
	incq	%r13
	jmp	.Lsum_ij
.Lsum_ij_done:

	# A[i][j] = (A[i][j] - s) / ljj
	leaq	(%r10,%rbx,8), %rax
	movsd	(%rax), %xmm1
	subsd	%xmm0, %xmm1
	divsd	%xmm8, %xmm1
	movsd	%xmm1, (%rax)

	addq	%r11, %r10
	incq	%r12
	jmp	.Lrow

.Lcolnext:
	incq	%rbx
	jmp	.Lcol

.Ldone:
	xorl	%eax, %eax		# return 0

.Lret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
