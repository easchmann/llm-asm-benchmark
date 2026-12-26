# long cholesky(long n, double *A)
#   %rdi = n (n >= 1), %rsi = A (n x n doubles, row-major)
# In-place Cholesky factorization (lower triangle, including diagonal).
# Returns j+1 on failure at column j, 0 on success.
#
# Canonical GNU as AT&T syntax: %-prefixed registers and
# displacement(base,index,scale) memory operands.
#
# Register usage (all caller-saved, no stack frame needed):
#   %rax = row stride in bytes (n * 8), reuse for return value only after
#   %r8  = j (current column)
#   %r9  = i (current row in inner loop)
#   %r10 = &A[j][0]
#   %r11 = &A[i][0]
#   %rcx = k (dot-product index)
#   %xmm0 = d / A[j][j] = sqrt(d)
#   %xmm1, %xmm2 = temporaries
#   %xmm3 = running sum
#
# The loops follow the naive C order exactly (sequential adds/muls,
# no FMA) so results are bit-identical to the straightforward
# reference implementation.

	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	movq	%rdi, %rax
	shlq	$3, %rax		# %rax = n * 8 (row stride in bytes)
	movq	%rsi, %r10		# %r10 = &A[j][0], j = 0 initially
	xorl	%r8d, %r8d		# j = 0

.Louter:
	# ---- d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 ----
	movsd	(%r10,%r8,8), %xmm0	# d = A[j][j]
	xorl	%ecx, %ecx		# k = 0
	testq	%r8, %r8
	je	.Ldiag
.Ldsum:
	movsd	(%r10,%rcx,8), %xmm1	# A[j][k]
	mulsd	%xmm1, %xmm1		# A[j][k]^2
	subsd	%xmm1, %xmm0		# d -= ...
	incq	%rcx
	cmpq	%r8, %rcx
	jb	.Ldsum

.Ldiag:
	# ---- if (!(d > 0)) return j + 1 ----
	# comisd: CF/OF set when unordered (NaN), so ja correctly fails
	# unless d is strictly greater than 0.
	xorps	%xmm2, %xmm2
	comisd	%xmm0, %xmm2
	ja	.Lok
	leaq	1(%r8), %rax
	ret

.Lok:
	# ---- A[j][j] = sqrt(d) ----
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r10,%r8,8)

	# ---- update column j in rows i = j+1 .. n-1 ----
	leaq	1(%r8), %r9		# i = j + 1
	cmpq	%rdi, %r9
	jae	.Lnext			# no rows below -> next column
	leaq	(%r10,%rax), %r11	# %r11 = &A[j+1][0]

.Linner:
	# s = sum_{k=0}^{j-1} A[i][k] * A[j][k]
	xorl	%ecx, %ecx		# k = 0
	xorps	%xmm3, %xmm3
	testq	%r8, %r8
	je	.Lupd
.Lisum:
	movsd	(%r11,%rcx,8), %xmm1	# A[i][k]
	movsd	(%r10,%rcx,8), %xmm2	# A[j][k]
	mulsd	%xmm2, %xmm1		# A[i][k] * A[j][k]
	addsd	%xmm1, %xmm3		# s += ...
	incq	%rcx
	cmpq	%r8, %rcx
	jb	.Lisum

.Lupd:
	# A[i][j] = (A[i][j] - s) / A[j][j]
	movsd	(%r11,%r8,8), %xmm1	# A[i][j]
	subsd	%xmm3, %xmm1		# - s
	divsd	%xmm0, %xmm1		# / A[j][j]
	movsd	%xmm1, (%r11,%r8,8)	# store (only touched for i >= j)

	addq	%rax, %r11		# next row
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Linner

.Lnext:
	addq	%rax, %r10		# %r10 = &A[j+1][0]
	incq	%r8			# j++
	cmpq	%rdi, %r8
	jb	.Louter

	xorl	%eax, %eax		# return 0
	ret

	.size	cholesky, .-cholesky
	.section .note.GNU-stack,"",@progbits
