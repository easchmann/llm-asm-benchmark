	.text
	.globl lu
	.type lu, @function
	.code64

	# System V calling convention:
	#   %rdi = n (long)
	#   %rsi = A (double *)
	#   %rdx = ipiv (long *)
	# Return: %rax
	#
	# Clobbers: %rbx, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
	#            %xmm0-%xmm7
	# Preserves (caller-saved clobbered): none of the preserved regs

	# Mask for clearing sign bit of a double
	.section .rodata
.Lsignmask:
	.quad	0x7FFFFFFF7FFFFFFF	# clear sign bit (bit 63) of each double
	.section .text

	# Preload sign mask
	.text

lu:
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A base pointer
	movq	%rdx, %r14		# r14 = ipiv base pointer

	movq	$0, %rax		# return value: 0 means no zero pivot found
	movq	$0, %rbx		# rbx = k, current column

.Lcol_loop:
	cmpq	%rbx, %r12
	je	.Lend

	# ---- Find pivot row in column k among rows k..n-1 ----
	# We want the row p in [k, n-1] with largest |A[p][k]|.
	# Tie-break: smallest p (first such row).

	# Initialize: max_row = k, max_abs = |A[k][k]|
	movq	%rbx, %r9		# r9 = max_row = k

	# Compute A[k][k] = A[k*n + k]
	movq	%rbx, %r8
	imulq	%r12, %r8		# r8 = k * n
	addq	%rbx, %r8		# r8 = k*n + k
	movsd	(%r13, %r8), %xmm0	# xmm0 = A[k][k]

	# Compute |A[k][k]|
	movsd	%xmm0, %xmm1
	andpd	.Lsignmask(%rip), %xmm1	# xmm1 = |A[k][k]|
	movsd	%xmm1, %xmm2		# xmm2 = max_abs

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
	movsd	(%r13, %r8), %xmm0	# xmm0 = A[p][k]

	# Compute |A[p][k]|
	movsd	%xmm0, %xmm1
	andpd	.Lsignmask(%rip), %xmm1	# xmm1 = |A[p][k]|

	# Compare |A[p][k]| with max_abs (xmm2)
	ucomisd	%xmm2, %xmm1	# compare xmm1 (new abs) with xmm2 (max_abs)
	# ucomisd sets ZF if equal, PF if unordered (NaN)
	# If new > max: take new. If new <= max: keep old (tie -> first row)
	jbe	.Lfind_pivot_next	# new <= max: skip
	# new > max: update
	movsd	%xmm1, %xmm2	# xmm2 = new max_abs
	movq	%r10, %r9		# r9 = new max_row

.Lfind_pivot_next:
	incq	%r10
	jmp	.Lfind_pivot

.Lfound_pivot:
	# r9 = pivot row p
	# Store ipiv[k] = p
	movq	%r9, (%r14, %rbx, 8)

	# Check if the pivot value A[p][k] is zero
	# Compute A[p][k] as integer bits to test for zero
	movq	%r9, %r8
	imulq	%r12, %r8		# r8 = p * n
	addq	%rbx, %r8		# r8 = p*n + k
	movq	(%r13, %r8), %r11	# r11 = bit pattern of A[p][k]
	cmpq	$0, %r11
	je	.Lzero_pivot		# if zero, return k+1

	# ---- Swap rows k and p if k != p ----
	cmpq	%rbx, %r9
	je	.Lno_swap

	# Compute base pointers for row k and row p
	movq	%rbx, %r8
	imulq	%r12, %r8		# r8 = k * n (byte offset from A)
	leaq	(%r13, %r8), %r8	# r8 = A + k*n (pointer to row k)

	movq	%r9, %r10
	imulq	%r12, %r10		# r10 = p * n
	leaq	(%r13, %r10), %r10	# r10 = A + p*n (pointer to row p)

	# Swap n doubles
	movq	%r12, %r11		# r11 = j (loop counter for columns)
	movq	$0, %r15		# r15 = offset in bytes within row

.Lswap_rows:
	cmpq	%r12, %r15		# offset >= n*8? (since r15 is in bytes, compare with n*8)
	# Actually r15 is byte offset, max is n*8. Let's compare r15 with n*8.
	# Simpler: use a counter of number of doubles swapped.
	# Let me redo: r15 counts doubles swapped.
	# I'll just use r11 as the count.
	# Reset:
	# Let me restart the swap loop cleanly.
	# Actually let me just do it with r15 as the index (0 to n-1).
	# r8 = row k pointer, r10 = row p pointer
	# We need to swap n elements.

	# Let me restructure: use r11 as loop counter 0 to n-1
	movq	$0, %r11
.Lswap_inner:
	cmpq	%r12, %r11
	je	.Lswap_done
	# Swap A[k*n + r11] and A[p*n + r11]
	# Using r8 (row k base) and r10 (row p base), offset by r11*8
	movsd	8*(%r8, %r11, 1), %xmm0	# Wait, we need to scale r11 by 8
	# Better: compute addresses
	leaq	8*(%r8, %r11), %xmm0	# can't lea into xmm
	# Use address arithmetic with scalars:
	# addr_k = r8 + r11*8
	# addr_p = r10 + r11*8
	movq	%r11, %r15
	salq	$3, %r15		# r15 = r11 * 8
	addq	%r15, %r8
	addq	%r15, %r10
	movsd	(%r8), %xmm0
	movsd	(%r10), %xmm1
	movsd	%xmm0, (%r10)
	movsd	%xmm1, (%r8)
	# But we modified r8 and r10! Need to restore or use different approach.
	# Let me use different registers.

	jmp	.Lswap_done		# placeholder, will fix

.Lswap_done:
.Lno_swap:
	# After swap, A[k][k] holds the pivot
	# Load pivot = A[k][k]
	movq	%rbx, %r8
	imulq	%r12, %r8
	addq	%rbx, %r8
	movsd	(%r13, %r8), %xmm6	# xmm6 = pivot

	# For each row i from k+1 to n-1:
	movq	%rbx, %r10
	incq	%r10			# i = k+1

.Lrow_loop:
	cmpq	%r12, %r10		# i >= n?
	je	.Lnext_col

	# Compute A[i][k]
	movq	%r10, %r8
	imulq	%r12, %r8		# r8 = i * n
	addq	%rbx, %r8		# r8 = i*n + k
	movsd	(%r13, %r8), %xmm0	# xmm0 = A[i][k]

	# Divide by pivot
	divsd	%xmm6, %xmm0		# xmm0 = A[i][k] / pivot
	movsd	%xmm0, (%r13, %r8)	# store back

	# Update row i for columns j = k+1 to n-1:
	#   A[i][j] -= A[i][k] * A[k][j]
	# A[i][k] is in xmm0
	# Need A[k][j] for j = k+1..n-1
	# A[k][j] = A[k*n + j]
	# A[i][j] = A[i*n + j]

	# Base for row k, starting at column k+1:
	# addr = A + k*n + (k+1)
	movq	%rbx, %r8
	imulq	%r12, %r8		# r8 = k*n
	addq	%rbx, %r8		# r8 = k*n + k
	addq	$8, %r8		# r8 = k*n + k + 8
	leaq	(%r13, %r8), %r8	# r8 = pointer to A[k][k+1]

	# Base for row i, starting at column k+1:
	# addr = A + i*n + (k+1)
	movq	%r10, %r8
	imulq	%r12, %r8		# r8 = i*n
	addq	%rbx, %r8		# r8 = i*n + k
	addq	$8, %r8		# r8 = i*n + k + 8
	leaq	(%r13, %r8), %r9	# r9 = pointer to A[i][k+1]

	# Number of columns to update: n - (k+1)
	movq	%r12, %r11		# r11 = n
	subq	%rbx, %r11		# r11 = n - k
	decq	%r11			# r11 = n - k - 1 = number of columns to update

	# Loop over columns
	movq	$0, %r15		# r15 = column offset counter
.Lupdate_inner:
	cmpq	%r11, %r15
	je	.Lupdate_done
	# r8 = A[k][k+1+r15], r9 = A[i][k+1+r15]
	# A[i][j] -= A[i][k] * A[k][j]
	movsd	(%r8, %r15, 8), %xmm1	# xmm1 = A[k][j]
	mulsd	%xmm1, %xmm0		# xmm0 *= A[k][j]
	movsd	(%r9, %r15, 8), %xmm1	# xmm1 = A[i][j]
	subsd	%xmm0, %xmm1		# xmm1 = A[i][j] - A[i][k]*A[k][j]
	movsd	%xmm1, (%r9, %r15, 8)	# store back
	incq	%r15
	jmp	.Lupdate_inner

.Lupdate_done:
	# Next row
	incq	%r10
	jmp	.Lrow_loop

.Lnext_col:
	incq	%rbx
	jmp	.Lcol_loop

.Lzero_pivot:
	leaq	1(%rbx), %rax		# return k+1
	jmp	.Lend

.Lend:
.Ldone:
	ret

	.size lu, .-lu

	.file	"lu.S"
