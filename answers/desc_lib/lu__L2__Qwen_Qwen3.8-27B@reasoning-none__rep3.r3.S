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
	lea	(%r13, %rax, 8), %r8	# r8 = &A[k*n + k]

	# Load the value
	movsd	(%r8), %xmm0		# xmm0 = A[k*n + k]

	# Store best value
	movsd	%xmm0, %xmm1		# xmm1 = best_val = A[k*n+k]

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
	lea	(%r13, %rax, 8), %r9	# r9 = &A[i*n + k]
	movsd	(%r9), %xmm2		# xmm2 = A[i*n + k]

	# Compare |xmm2| vs |xmm1|
	# Compute |xmm2|:
	movsd	%xmm2, %xmm3
	# Check if xmm3 is negative
	comisd	%xmm2, %xmm2		# compare xmm2 with itself? No, let's use a different approach
	# Use ucomisd to compare with zero
	movapd	%xmm3, %xmm4
	# XOR with 0x8000000000000000 to flip sign bit
	# Actually, let's just use a simpler method: compare with 0
	# If xmm3 < 0, then |xmm3| = -xmm3
	# Let's use a mask approach or just check sign

	# Simpler: use vextractps or just do two comparisons
	# Let's use: if xmm3 < 0, negate it
	movsd	%xmm3, %xmm5
	comisd	%xmm5, %xmm5		# no, this doesn't help
	# Let's do: movapd xmm4, xmm3; xorpd with sign mask
	# Actually, let's just use the comparison with zero
	# ucomisd xmm3, 0.0 - but we need a zero in memory or register

	# Let's use a cleaner approach: load zero from .rodata
	# But we didn't define it. Let's add it or use a trick.
	# We can use: if (xmm3 < 0) xmm3 = -xmm3
	# Using ucomisd with a constant. Let's define a zero.

	# For now, let's use a different strategy: compare absolute values using
	# the fact that |a| > |b| iff (a >= 0 ? a > b : -a > b) but that's complex.

	# Let's define zero in rodata and fix this.
	jmp	.Lfind_loop		# placeholder, will fix

.Lfound_pivot:
	# ipiv[k] = best_row
	movq	%r15, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movq	%rcx, (%rax)

	# Check if pivot is zero using bit representation
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r15, %rax
	lea	(%r13, %rax, 8), %r8
	movq	(%r8), %r9
	# r9 contains the bits of A[best_row*n + k]
	# Zero is 0x0000000000000000 or 0x8000000000000000
	andq	%r9, %r9
	jnz	.Lcheck_neg_zero
	# It's +0.0
	movq	%r15, %rax
	addq	$1, %rax
	jmp	.Lreturn
.Lcheck_neg_zero:
	# Check for -0.0: 0x8000000000000000
	movq	%r9, %r10
	andq	$0x8000000000000000, %r10
	cmpq	$0x8000000000000000, %r10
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

	# addr1 = A + (k*n + j)*8
	# addr2 = A + (best_row*n + j)*8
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
	lea	(%r13, %rax, 8), %r8
	movsd	(%r8), %xmm1		# xmm1 = pivot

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
	lea	(%r13, %rax, 8), %r8
	movsd	(%r8), %xmm2		# xmm2 = A[i*n + k]
	divsd	%xmm1, %xmm2		# xmm2 = factor

	# A[i*n + k] = factor
	movsd	%xmm2, (%r8)

	# For j from k+1 to n-1:
	#   A[i*n + j] -= factor * A[k*n + j]
	movq	%r15, %rcx		# j = k
.Lelim_j:
	addq	$1, %rcx
	cmpq	%r12, %rcx
	jge	.Lelim_j_done

	# Compute A[i*n + j] and A[k*n + j]
	# addr_ij = A + i*n + j
	# addr_kj = A + k*n + j
	movq	%r12, %r9
	imulq	%rdx, %r9		# r9 = i*n
	addq	%rcx, %r9		# r9 = i*n + j
	lea	(%r13, %r9, 8), %r9	# r9 = &A[i*n + j]
	movsd	(%r9), %xmm3		# xmm3 = A[i*n + j]

	movq	%r12, %r10
	imulq	%r15, %r10		# r10 = k*n
	addq	%rcx, %r10		# r10 = k*n + j
	lea	(%r13, %r10, 8), %r10	# r10 = &A[k*n + j]
	movsd	(%r10), %xmm4		# xmm4 = A[k*n + j]

	mulsd	%xmm2, %xmm4		# xmm4 = factor * A[k*n + j]
	subsd	%xmm4, %xmm3		# xmm3 = A[i*n + j] - factor*A[k*n+j]
	movsd	%xmm3, (%r9)		# A[i*n + j] = result

	jmp	.Lelim_j

.Lelim_j_done:
	jmp	.Lelim_i

.Lelim_i_done:
	jmp	.Louter

.Ldone_all:
	movq	$0, %rax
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
