	.section .rodata
.align 8
.LC_zero:
	.quad	0.0

	.section .text
	.globl lu
	.type lu, @function

# long lu(long n, double *A, long *ipiv)
# %rdi = n, %rsi = A, %rdx = ipiv, return in %rax
# A is n x n row-major of doubles
# ipiv is n longs (output)

lu:
	pushq	%rbp
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A
	movq	%rdx, %r14		# r14 = ipiv
	movq	$0, %rax		# return 0 if no zero pivot

	# k loop
	movq	$0, %r15		# k = 0

.Louter:
	cmpq	%r12, %r15
	jge	.Ldone_all

	# === Find pivot: find best_row in [k, n-1] maximizing |A[i*n + k]| ===
	# Initialize with i = k
	movq	%r15, %rcx		# best_row = k

	# Compute addr of A[k*n + k]
	movq	%r12, %rax
	imulq	%r15, %rax		# rax = n*k
	addq	%r15, %rax		# rax = n*k + k
	movsd	(%r13, %rax, 1), %xmm0  # xmm0 = A[k*n + k]

	# Store best value's absolute representation
	movsd	%xmm0, %xmm1		# best_val = A[k*n+k]

	# Loop i from k+1 to n-1
	movq	%r15, %rdx		# i = k (we'll increment to k+1 first)

.Lfind_loop:
	addq	$1, %rdx
	cmpq	%r12, %rdx
	jge	.Lfound_pivot

	# i = rdx, compute A[i*n + k]
	movq	%r12, %rax
	imulq	%rdx, %rax
	addq	%r15, %rax
	movsd	(%r13, %rax, 1), %xmm2  # xmm2 = A[i*n + k]

	# Compare |xmm2| vs |xmm1|
	# Compute |xmm2|:
	movsd	%xmm2, %xmm3
	# Check if xmm3 is negative
	movsd	.LC_zero(%rip), %xmm5
	ucomisd	%xmm3, %xmm5	# compare xmm3 vs 0
	jb	.Lneg_xmm2
	# xmm3 >= 0, abs = xmm3
	jmp	.Lhave_abs2
.Lneg_xmm2:
	# xmm3 < 0, abs = -xmm3
	movsd	%xmm3, %xmm6
	movsd	.LC_zero(%rip), %xmm6
	subsd	%xmm3, %xmm6
	movsd	%xmm6, %xmm3
.Lhave_abs2:
	# Now xmm3 = |xmm2|

	# abs of xmm1:
	movsd	%xmm1, %xmm4
	movsd	.LC_zero(%rip), %xmm5
	ucomisd	%xmm4, %xmm5
	jb	.Lneg_xmm1
	jmp	.Lhave_abs1
.Lneg_xmm1:
	movsd	%xmm4, %xmm6
	movsd	.LC_zero(%rip), %xmm6
	subsd	%xmm4, %xmm6
	movsd	%xmm6, %xmm4
.Lhave_abs1:
	# xmm4 = |xmm1|

	# Compare xmm3 > xmm4
	comisd	%xmm4, %xmm3
	jbe	.Lnot_better

	# |xmm2| > |xmm1|, update
	movsd	%xmm2, %xmm1		# best_val = A[i*n+k]
	movq	%rdx, %rcx		# best_row = i
.Lnot_better:
	jmp	.Lfind_loop

.Lfound_pivot:
	# ipiv[k] = best_row
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%rax, %r14
	movq	%rcx, (%r14)

	# Check if pivot is zero using bit representation
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r15, %rax
	movq	(%r13, %rax, 1), %r8
	# r8 contains the bits of A[best_row*n + k]
	# Zero is 0x0000000000000000 or 0x8000000000000000
	andq	%r8, %r8
	jnz	.Lcheck_neg_zero
	# It's +0.0
	movq	%r15, %rax
	addq	$1, %rax
	jmp	.Lreturn
.Lcheck_neg_zero:
	# Check for -0.0: 0x8000000000000000
	movq	%r8, %r9
	andq	$0x8000000000000000, %r9
	cmpq	$0x8000000000000000, %r9
	jne	.Lnot_zero_pivot
	# It's -0.0
	movq	%r15, %rax
	addq	$1, %rax
	jmp	.Lreturn
.Lnot_zero_pivot:
	jmp	.Lcontinue_elim

.Lcontinue_elim:
	# === Swap rows k and best_row if best_row != k ===
	cmpq	%rcx, %r15
	je	.Lno_swap

	# Swap A[k*n + j] and A[best_row*n + j] for j = k to n-1
	# Compute base offsets
	movq	%r12, %rax
	imulq	%r15, %rax		# rax = k*n (base for row k)
	movq	%r12, %rbx
	imulq	%rcx, %rbx		# rbx = best_row*n (base for row best_row)

	movq	%r15, %rdx		# j = k
.Lswap_loop:
	cmpq	%r12, %rdx
	jge	.Lswap_done

	# addr1 = r13 + rax + rdx*8
	# addr2 = r13 + rbx + rdx*8
	lea	(%r13, %rax, 1, %rdx, 8), %r8  # invalid, need separate approach
	# Let me fix: compute addresses separately
	movq	%r12, %r10
	imulq	%rdx, %r10		# r10 = j*8? No, j is index, we need byte offset
	# Actually for swap, we just need to swap elements
	# addr1 = A + (k*n + j)*8, addr2 = A + (best_row*n + j)*8
	# rax = k*n, so addr1 = A + (rax + j)*8
	# rbx = best_row*n, so addr2 = A + (rbx + j)*8
	
	# Let me redo the swap with proper addressing
	movq	%r12, %r10
	imulq	%rdx, %r10		# r10 = j (as index)
	addq	%r15, %r10		# r10 = k*n + j? No, rax is already k*n
	
	# Simpler: just compute the full offset
	movq	%r12, %r10
	imulq	%r15, %r10		# r10 = k*n
	addq	%rdx, %r10		# r10 = k*n + j
	lea	(%r13, %r10, 8), %r10	# r10 = &A[k*n+j]
	
	movq	%r12, %r11
	imulq	%rcx, %r11		# r11 = best_row*n
	addq	%rdx, %r11		# r11 = best_row*n + j
	lea	(%r13, %r11, 8), %r11	# r11 = &A[best_row*n+j]
	
	movsd	(%r10), %xmm0		# xmm0 = A[k*n+j]
	movsd	(%r11), %xmm2		# xmm2 = A[best_row*n+j]
	movsd	%xmm0, (%r11)		# A[best_row*n+j] = A[k*n+j]
	movsd	%xmm2, (%r10)		# A[k*n+j] = old A[best_row*n+j]
	
	addq	$1, %rdx
	jmp	.Lswap_loop
.Lswap_done:

.Lno_swap:
	jmp	.Lelim_start

.Lelim_start:
	# === Elimination ===
	# pivot = A[k*n + k]
	movq	%r12, %rax
	imulq	%r15, %rax
	addq	%r15, %rax
	movsd	(%r13, %rax, 1), %xmm1	# xmm1 = pivot

	# For each i from k+1 to n-1:
	movq	%r15, %rdx		# i = k
.Lelim_i:
	addq	$1, %rdx
	cmpq	%r12, %rdx
	jge	.Lelim_i_done

	# factor = A[i*n + k] / pivot
	movq	%r12, %rax
	imulq	%rdx, %rax
	addq	%r15, %rax
	movsd	(%r13, %rax, 1), %xmm2	# xmm2 = A[i*n + k]
	divsd	%xmm1, %xmm2			# xmm2 = factor

	# A[i*n + k] = factor
	movsd	%xmm2, (%r13, %rax, 1)

	# For j from k+1 to n-1:
	#   A[i*n + j] -= factor * A[k*n + j]
	movq	%r15, %rcx		# j = k
.Lelim_j:
	addq	$1, %rcx
	cmpq	%r12, %rcx
	jge	.Lelim_j_done

	# Compute A[i*n + j] and A[k*n + j]
	# addr_ij = r13 + i*n + j
	# addr_kj = r13 + k*n + j
	movq	%r12, %r8
	imulq	%rdx, %r8			# r8 = i*n
	addq	%rcx, %r8			# r8 = i*n + j
	movsd	(%r13, %r8, 1), %xmm3	# xmm3 = A[i*n + j]

	movq	%r12, %r9
	imulq	%r15, %r9			# r9 = k*n
	addq	%rcx, %r9			# r9 = k*n + j
	movsd	(%r13, %r9, 1), %xmm4	# xmm4 = A[k*n + j]

	mulsd	%xmm2, %xmm4			# xmm4 = factor * A[k*n + j]
	subsd	%xmm4, %xmm3			# xmm3 = A[i*n + j] - factor*A[k*n+j]
	movsd	%xmm3, (%r13, %r8, 1)	# A[i*n + j] = result

	jmp	.Lelim_j

.Lelim_j_done:
	jmp	.Lelim_i

.Lelim_i_done:
	jmp	.Louter

.Ldone_all:
	jmp	.Lreturn

.Lreturn:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rdx
	popq	%rcx
	popq	%rbx
	popq	%rbp
	ret

	.size lu, .-lu
