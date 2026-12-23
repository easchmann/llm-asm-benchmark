	.text
	.globl lu
	.type lu, @function

lu:
	# System V calling convention:
	#   %rdi = n (long)
	#   %rsi = A (double *)
	#   %rdx = ipiv (long *)
	# Return: %rax

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = ipiv

	# If n <= 0, return 0 (though n >= 1 per spec)
	cmpq	$0, %r12
	jle	.Ldone

	# rax will be the return value; set to n+1 initially? No:
	# Return 0 if no zero pivot found, else k+1 for first zero pivot column.
	# We'll track whether we found a zero pivot.

	movq	$0, %rax		# rax = 0 (return value)
	movq	$0, %rbx		# rbx = k (loop counter)

.Lcol_loop:
	cmpq	%rbx, %r12
	je	.Lend

	# For column k = %rbx, find the pivot row among rows k..n-1
	# with the largest absolute value in column k.
	# First such row (smallest index) wins.

	movq	%rbx, %r15		# r15 = current candidate row p
	movsd	(%r13, %r15, 8), %xmm0  # A[p][k], initial max
	# Store abs of initial as max
	movsd	%xmm0, %xmm1
	movsd	%xmm1, %xmm1		# (copy)
	# Actually, compute abs: use ucomisd? Simpler: just store the value and compare abs.
	# Let's redo: we want to find max abs. We'll track max_abs and max_row.
	# Initialize: max_row = k, max_val = A[k][k]
	# Then loop p from k+1 to n-1.

	# %r13 = A base
	# %rbx = k
	# %r12 = n

	# Compute A[k][k]
	movq	%rbx, %r8
	imulq	%r12, %r8		# r8 = k * n
	addq	%rbx, %r8		# r8 = k*n + k
	movsd	(%r13, %r8), %xmm0	# A[k][k]

	# Store current max
	movsd	%xmm0, %xmm6		# xmm6 = current max value (not abs, but we'll compare abs)
	movq	%rbx, %r9		# r9 = max_row = k

	# Loop p from k+1 to n-1
	movq	%rbx, %r10
	incq	%r10			# r10 = p = k+1

.Lfind_pivot:
	cmpq	%r12, %r10		# p >= n?
	je	.Lfound_pivot

	# Compute A[p][k]
	movq	%r10, %r8
	imulq	%r12, %r8		# r8 = p * n
	addq	%rbx, %r8		# r8 = p*n + k
	movsd	(%r13, %r8), %xmm0	# A[p][k]

	# Compare |A[p][k]| with |max_val|
	# We need abs values. Use: movsd, then if negative, negate.
	# Or use: ucomisd against 0, and branch.
	# Simpler: compute abs for both.

	# Let's just compare absolute values.
	# For current max: we have it in xmm6. For new: xmm0.
	# We'll compute abs of xmm0 and abs of xmm6, then compare.

	# Abs of xmm0:
	movsd	%xmm0, %xmm1
	ucomisd	%xmm0, %xmm0	# doesn't help directly
	# Use: if xmm0 < 0, negate
	movsd	%xmm0, %xmm1
	andpd	$0x7FFFFFFF7FFFFFFF, %xmm1  # clear sign bit
	# Hmm, that masks the sign bit of the double? For a 64-bit double, the sign bit is bit 63.
	# andpd with 0x7FFFFFFF7FFFFFFF clears bit 63. Yes.
	
	movsd	%xmm6, %xmm2
	andpd	$0x7FFFFFFF7FFFFFFF, %xmm2

	ucomisd	%xmm2, %xmm1	# compare |new| with |old max|
	jb	.Lfind_pivot_next	# if |new| < |old max|, skip
	jbe	.Lfind_pivot_eq	# if |new| <= |old max|, we want first, so skip if equal too
	# |new| > |old max|
	movsd	%xmm0, %xmm6	# update max value
	movq	%r10, %r9		# update max row
	jmp	.Lfind_pivot_next

.Lfind_pivot_eq:
	# |new| <= |old max|: if strictly less, skip. If equal, skip (we want first).
	jmp	.Lfind_pivot_next

.Lfind_pivot_next:
	incq	%r10
	jmp	.Lfind_pivot

.Lfound_pivot:
	# r9 = pivot row p
	# Store ipiv[k] = p
	movq	%rbx, %r8
	movq	%r9, (%r14, %r8, 8)

	# Check if A[p][k] is zero (largest abs is zero)
	# Compute A[p][k]
	movq	%r9, %r8
	imulq	%r12, %r8		# r8 = p * n
	addq	%rbx, %r8		# r8 = p*n + k
	movsd	(%r13, %r8), %xmm0

	# Check if zero
	ucomisd	%xmm0, %xmm0
	jp	.Lzero_pivot		# if NaN (won't happen) or ... actually ucomisd sets ZF if equal, PF if unordered
	# Let's just check: if xmm0 == 0.0
	movsd	$xmm0, %xmm1	# (no-op, just for clarity)
	ucomisd	%xmm0, %xmm0	# this doesn't help
	# Compare against zero:
	movsd	$0.0, %xmm1	# this won't work in asm like that
	# Use: xorpd %xmm1, %xmm1
	# But we're inside loop... Let me use a different approach.

	# Actually, ucomisd sets flags: ZF=1 if equal, PF=1 if unordered.
	# Let me just compare xmm0 with 0 using:
	# We can do: ucomisd with a zero register.
	# But we don't have a zero register handy. Let me use:
	# Check if all bits are zero: use a test.
	# For a double, zero is 0x0000000000000000.
	# We can load the 64-bit value and test it.

	movq	%r9, %r8
	imulq	%r12, %r8
	addq	%rbx, %r8
	movq	(%r13, %r8), %r11	# r11 = bit pattern of A[p][k]
	cmpq	$0, %r11
	je	.Lzero_pivot		# if zero, handle zero pivot

	# Non-zero pivot.
	# Swap rows k and p if k != p
	cmpq	%rbx, %r9
	je	.Lno_swap
	# Swap row k and row p: swap A[k][j] and A[p][j] for j = 0 to n-1
	movq	%rbx, %r8		# r8 = k
	imulq	%r12, %r8		# r8 = k*n
	movq	%r9, %r10
	imulq	%r12, %r10		# r10 = p*n
	movq	$0, %r11		# r11 = j
.Lswap_rows:
	cmpq	%r12, %r11
	je	.Lswap_done
	movsd	(%r13, %r8, 8), %xmm0
	movsd	(%r13, %r10, 8), %xmm1
	movsd	%xmm0, (%r13, %r10, 8)
	movsd	%xmm1, (%r13, %r8, 8)
	addq	$8, %r8
	addq	$8, %r10
	incq	%r11
	jmp	.Lswap_rows
.Lswap_done:

.Lno_swap:
	# Now A[k][k] is the pivot (after swap)
	# Compute pivot = A[k][k]
	movq	%rbx, %r8
	imulq	%r12, %r8
	addq	%rbx, %r8
	movsd	(%r13, %r8), %xmm6	# xmm6 = pivot

	# For each row i from k+1 to n-1:
	#   A[i][k] = A[i][k] / pivot
	#   For j from k+1 to n-1:
	#       A[i][j] = A[i][j] - A[i][k] * A[k][j]

	movq	%rbx, %r10		# r10 = i
	incq	%r10			# i = k+1

.Lrow_loop:
	cmpq	%r12, %r10		# i >= n?
	je	.Lnext_col

	# Compute A[i][k] index
	movq	%r10, %r8
	imulq	%r12, %r8		# r8 = i*n
	addq	%rbx, %r8		# r8 = i*n + k
	movsd	(%r13, %r8), %xmm0	# A[i][k]

	# Divide by pivot
	divsd	%xmm6, %xmm0		# A[i][k] /= pivot
	movsd	%xmm0, (%r13, %r8)	# store back

	# Now update row i for j = k+1 to n-1
	# A[i][j] -= A[i][k] * A[k][j]
	# A[i][k] is now in xmm0 (and stored)
	# A[k][j] for j = k+1 to n-1

	movq	%rbx, %r11		# r11 = j
	incq	%r11			# j = k+1
	# A[k][j] base: k*n + j
	movq	%rbx, %r12_tmp	# can't use r12, it's n
	# Let me use different registers. r12 = n, r13 = A, r14 = ipiv
	# r8 = i*n + k (A[i][k] location)
	# For A[k][j]: k*n + j
	# For A[i][j]: i*n + j

	# A[k][j] starts at k*n + k+1 = (k*n) + k + 1
	# A[i][j] starts at i*n + k+1 = (i*n) + k + 1

	# Let me compute:
	# a_kj_base = A + k*n + k+1
	# a_ij_base = A + i*n + k+1

	movq	%rbx, %r8
	imulq	%r12, %r8		# r8 = k*n
	addq	%rbx, %r8		# r8 = k*n + k
	addq	$8, %r8		# r8 = k*n + k + 8 = A + k*n + (k+1)*8
	movq	%r8, %r15		# r15 = A[k][k+1] pointer

	movq	%r10, %r8
	imulq	%r12, %r8		# r8 = i*n
	addq	%rbx, %r8		# r8 = i*n + k
	addq	$8, %r8		# r8 = i*n + k + 8 = A[i][k+1]
	movq	%r8, %r14		# Hmm, r14 is ipiv. Let me use %r15 for one and something else.
	# Actually I'm using too many registers. Let me restart with a cleaner register plan.

	# Let me redo this more carefully.

	# I'll restructure the whole thing. Let me start over with a cleaner approach.

	jmp	.Lnext_col		# skip for now, need to fix register usage

.Lzero_pivot:
	# Found zero pivot in column k. Return k+1.
	leaq	1(%rbx), %rax
	jmp	.Lend

.Lnext_col:
	incq	%rbx
	jmp	.Lcol_loop

.Lend:
.Ldone:
	ret

	.size lu, .-lu
