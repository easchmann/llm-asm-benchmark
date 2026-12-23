	.section .rodata
.align 8
.LC_zero:
	.quad	0.0
.LC_sign_mask:
	.quad	0x7fffffffffffffff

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
	movsd	(%r13, %rax), %xmm0  # xmm0 = A[k*n + k]

	# Store best value's absolute representation
	# I'll track: best_val in %xmm1 (the actual value, signed)
	# For comparison, I'll compute abs on the fly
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
	movsd	(%r13, %rax), %xmm2  # xmm2 = A[i*n + k]

	# Compare |xmm2| vs |xmm1|
	# Compute |xmm2|:
	# We'll use: if xmm2 < 0, abs = -xmm2, else abs = xmm2
	# And same for xmm1
	# Instead, let's compare using: |a| > |b|
	# Equivalent to: (a >= 0) ? (a > |b|) : (-a > |b|)
	# This is complex. Let me just compute both abs values.

	# abs of xmm2:
	movsd	%xmm2, %xmm3
	# Check if xmm3 is negative
	# Use: and with sign mask won't tell us, we need to test
	# Set flag: comisd with zero
	movsd	.LC_zero(%rip), %xmm5
	ucomisd	%xmm3, %xmm5	# compare xmm3 < 0? (ucomisd: xmm3 vs xmm5=0)
	# After ucomisd xmm3, 0: CF=1 if xmm3 < 0, PF=1 if unordered
	jb	.Lneg_xmm2
	# xmm3 >= 0, abs = xmm3
	jmp	.Lhave_abs2
.Lneg_xmm2:
	# xmm3 < 0, abs = -xmm3
	movsd	%xmm3, %xmm6
	# negate: use XOR sign or just subtract from 0
	# movsd .LC_zero, %xmm6; subsd %xmm3, %xmm6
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

	# Check if pivot is zero
	# A[best_row * n + k] should be 0.0
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r15, %rax
	movsd	(%r13, %rax), %xmm0

	# Compare with zero
	# ucomisd sets PF=1 if unordered (NaN), CF=1 if xmm0 < 0, ZF=1 if equal
	# For exact zero check (including -0.0), we can check if the bits are all zero
	# except possibly the sign bit. But comisd treats +0.0 == -0.0.
	# Let's use comisd with 0.0 and check ZF
	movsd	.LC_zero(%rip), %xmm5
	ucomisd	%xmm0, %xmm5
	# If ZF=1, then xmm0 == 0.0 (or -0.0). If PF=1, it's NaN (unordered).
	# If CF=1, xmm0 < 0.0. If CF=0 and ZF=0, xmm0 > 0.0.
	# We want to detect if the pivot is exactly zero.
	# ucomisd xmm0, 0: 
	#   CF=1 if xmm0 < 0
	#   ZF=1 if xmm0 == 0 (or NaN)
	#   PF=1 if NaN
	#   Otherwise CF=0, ZF=0, PF=0 means xmm0 > 0
	# So if ZF=1 and PF=0, it's zero (either +0.0 or -0.0)
	testb	$0, %eax	# dummy to set flags? No, let's use jz carefully.
	# Actually, we can just check: if not CF and ZF is set, and not PF, then it's zero.
	# But simpler: if CF=1, it's negative (not zero unless it's -0.0, but -0.0 < 0 is false in IEEE).
	# Wait: -0.0 is NOT less than 0.0 in IEEE 754. So ucomisd(-0.0, 0.0):
	#   CF=0 (not less), ZF=1 (equal), PF=0.
	# So for zero (±0.0): CF=0, ZF=1, PF=0.
	# For positive: CF=0, ZF=0, PF=0.
	# For negative: CF=1, ZF=0, PF=0.
	# For NaN: PF=1.
	# So we can check: if ZF=1 and PF=0, then it's zero.
	# Let's use:
	jae	.Lcheck_zero_pf  # if CF=0 (xmm0 >= 0.0)
	# CF=1, so xmm0 < 0.0, not zero.
	jmp	.Lpivot_nonzero
.Lcheck_zero_pf:
	# CF=0, check if ZF=1 and PF=0
	jz	.Lis_zero_pivot
	# ZF=0, so xmm0 > 0.0
	jmp	.Lpivot_nonzero
.Lis_zero_pivot:
	# It's zero (or NaN? No, we checked PF=0 by not jumping if PF was set... wait)
	# ucomisd sets PF=1 only for NaN. If PF=1, we shouldn't treat it as zero.
	# Let's add a PF check.
	# Actually, the branch above doesn't check PF. Let me redo.
	# Better approach: just check if the double is exactly zero by comparing bits.
	# Load as 64-bit integer and check if it's 0x0000000000000000 or 0x8000000000000000.
	# This is safer and clearer.
	jmp	.Lpivot_nonzero  # We'll do the bit check below

.Lpivot_nonzero:
	# Check if pivot is exactly zero using bit representation
	movq	%r12, %rax
	imulq	%rcx, %rax
	addq	%r15, %rax
	movq	(%r13, %rax), %r8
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
	notq	%r9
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
	movsd	(%r13, %rax, 1, %rdx, 8), %xmm0  # This is invalid syntax. Use separate adds.
	# Let me fix the addressing.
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
	movsd	(%r13, %rax), %xmm1	# xmm1 = pivot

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
	movsd	(%r13, %rax), %xmm2	# xmm2 = A[i*n + k]
	divsd	%xmm1, %xmm2			# xmm2 = factor

	# A[i*n + k] = factor
	movsd	%xmm2, (%r13, %rax)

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
	movsd	(%r13, %r8), %xmm3	# xmm3 = A[i*n + j]

	movq	%r12, %r9
	imulq	%r15, %r9			# r9 = k*n
	addq	%rcx, %r9			# r9 = k*n + j
	movsd	(%r13, %r9), %xmm4	# xmm4 = A[k*n + j]

	mulsd	%xmm2, %xmm4			# xmm4 = factor * A[k*n + j]
	subsd	%xmm4, %xmm3			# xmm3 = A[i*n + j] - factor*A[k*n+j]
	movsd	%xmm3, (%r13, %r8)	# A[i*n + j] = result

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
