	.text
	.globl	cholesky
	.type	cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n
#   rsi = A
#
# Registers used:
#   r8  = current row i
#   r9  = current column j
#   r10 = inner-product index k
#   r11 = &A[i*n]
#   rcx = &A[j*n]
#   rdx = row stride in bytes (8*n)
#   xmm0 = accumulated sum

cholesky:
	leaq	(,%rdi,8), %rdx
	xorl	%r8d, %r8d
	movq	%rsi, %r11

.Lrow_loop:
	xorl	%r9d, %r9d
	movq	%rsi, %rcx

.Lcolumn_loop:
	# Start with the original lower-triangular entry A[i,j].
	movsd	(%r11,%r9,8), %xmm0

	# sum -= L[i,k] * L[j,k], for k = 0,...,j-1
	xorl	%r10d, %r10d
	testq	%r9, %r9
	je	.Ldot_done

.Ldot_loop:
	movsd	(%r11,%r10,8), %xmm1
	mulsd	(%rcx,%r10,8), %xmm1
	subsd	%xmm1, %xmm0
	incq	%r10
	cmpq	%r9, %r10
	jb	.Ldot_loop

.Ldot_done:
	cmpq	%r8, %r9
	je	.Ldiagonal

	# Off-diagonal element: L[i,j] = sum / L[j,j].
	divsd	(%rcx,%r9,8), %xmm0
	movsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	addq	%rdx, %rcx
	jmp	.Lcolumn_loop

.Ldiagonal:
	# The leading block is not positive definite if the diagonal
	# pivot is nonpositive.  The branch also rejects an unordered NaN.
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lnot_positive_definite

	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r11,%r9,8)

	incq	%r8
	addq	%rdx, %r11
	cmpq	%rdi, %r8
	jb	.Lrow_loop

	xorl	%eax, %eax
	ret

.Lnot_positive_definite:
	leaq	1(%r8), %rax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
