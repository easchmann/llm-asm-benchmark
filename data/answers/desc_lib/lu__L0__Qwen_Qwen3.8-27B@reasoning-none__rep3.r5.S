	.text
	.globl lu
	.type lu, @function

lu:
	# System V: rdi = n, rsi = A, rdx = ipiv
	# return in rax

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11
	pushq	%r9
	pushq	%r10

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r14		# ipiv
	movq	$0, %rax		# info = 0

	# k = 0
	movq	$0, %r11		# k

.Louter_loop:
	cmpq	%r12, %r11
	jge	.Ldone_outer	# if k >= n, done

	# p = k
	movq	%r11, %r15		# p

	# Find max absolute value in column k from row k+1 to n-1
	movq	%r11, %rbx		# i = k
	addq	$1, %rbx		# i = k+1
	cmpq	%r12, %rbx
	jge	.Lno_pivots	# if i >= n, no pivots

	# Compare A[i*n+k] with A[p*n+k] for i = k+1..n-1
	# Current max abs is at A[p*n+k]
	# Compute base offset for p: p*n + k
	movq	%r15, %r9
	imulq	%r12, %r9		# r9 = p*n
	addq	%r11, %r9		# r9 = p*n + k
	movsd	(%r13,%r9,8), %xmm0	# xmm0 = A[p*n+k]
	movsd	%xmm0, %xmm1		# xmm1 = copy
	andps	.Lfabs_mask(%rip), %xmm1	# fabs: clear sign bit
	movsd	%xmm1, %xmm2		# store fabs of current max

	# Loop i from k+1 to n-1
.Lfind_pivot:
	# Compute A[i*n+k]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm3
	movsd	%xmm3, %xmm4
	andps	.Lfabs_mask(%rip), %xmm4	# fabs
	ucomisd	%xmm2, %xmm4	# compare fabs(A[i*n+k]) > current max?
	jbe	.Lnext_i		# if not greater, next
	# p = i
	movq	%rbx, %r15		# p = i
	movsd	%xmm4, %xmm2		# update max abs
.Lnext_i:
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lfind_pivot
.Lno_pivots:

	# ipiv[k] = p
	leaq	(%r14,%r11,8), %r9
	movq	%r15, (%r9)

	# Check if A[p*n+k] != 0.0
	# Compute index p*n + k
	movq	%r15, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm0
	# Compare with 0.0
	ucomisd	.Lzero(%rip), %xmm0
	# If A[p*n+k] == 0.0, ZF=1
	# If A[p*n+k] < 0.0, CF=1
	# If A[p*n+k] > 0.0, CF=0, ZF=0
	# If unordered (NaN), PF=1, CF=0, ZF=0
	# We want to go to zero path if value is exactly 0.0 (ZF=1)
	# For NaN, we treat as non-zero (since NaN != 0.0 is true in C)
	# ucomisd sets flags: PF=1 if unordered, CF=0, ZF=0
	# For zero: ZF=1
	# We need to check if the value is exactly 0.0
	# The issue: ucomisd doesn't directly give us a "is zero" flag
	# We need to compare with 0.0 and check for equality
	# Let's use a different approach: compare with 0.0 using comisd (ordered)
	# Actually, let's just check if the value is 0.0 by comparing bit pattern
	# Or we can use: if value == 0.0 (signed or unsigned), treat as zero
	# Let's use a cleaner approach: store the value, then compare

	# Reload the value for a clean comparison
	movsd	(%r13,%r9,8), %xmm5
	ucomisd	.Lzero(%rip), %xmm5
	# ZF=1 if equal (which includes both +0.0 and -0.0? No, ucomisd treats them as equal)
	# Actually, in IEEE 754, +0.0 and -0.0 are considered equal
	# So ZF=1 means the value is 0.0 (either sign)
	# If PF=1, it's NaN (unordered)
	# We want zero path if value is exactly 0.0 (not NaN)
	# Check: if PF=1 (NaN), treat as non-zero
	# If ZF=1 and PF=0, it's zero
	# Use testl on eflags? No, we need to check both CF and ZF
	# ucomisd: 
	#   ordered: CF=0, ZF=0/1, PF=0
	#   unordered (NaN): CF=0, ZF=0, PF=1
	# So for zero: CF=0, ZF=1, PF=0
	# We can check: if (ZF == 1 && PF == 0) then zero

	# Let's save eflags and test
	pushfq
	popq	%rcx
	# Check ZF bit (bit 6) and PF bit (bit 2)
	movq	%rcx, %rdx
	# ZF is bit 6: test with 1<<6 = 0x40
	# PF is bit 2: test with 1<<2 = 0x04
	# We want ZF=1 and PF=0
	andq	$0x40, %rdx
	cmpq	$0x40, %rdx
	jne	.Lnonzero_path	# if ZF not set, not zero (or NaN)
	# Check PF: if PF is set, it's NaN
	andq	$0x04, %rcx
	jnz	.Lnonzero_path	# if PF set, it's NaN, treat as non-zero

	# It's zero
	jmp	.Lzero_path

.Lnonzero_path:
	# Non-zero path:
	# If p != k, swap rows k and p
	cmpq	%r11, %r15
	je	.Lno_swap
	# Swap rows: for j = 0 to n-1, swap A[k*n+j] and A[p*n+j]
	movq	%r11, %r9		# row k base offset factor
	imulq	%r12, %r9		# r9 = k*n
	movq	%r15, %r10
	imulq	%r12, %r10		# r10 = p*n
	movq	$0, %rbx		# j = 0
.Lswap_loop:
	cmpq	%r12, %rbx
	jge	.Lswap_done
	# Compute offsets for A[k*n+j] and A[p*n+j]
	movq	%rbx, %r15		# save j
	leaq	(%r9,%r15,8), %r15	# r15 = k*n + j
	leaq	(%r10,%rbx,8), %r9	# r9 = p*n + j
	movsd	(%r13,%r15,8), %xmm0
	movsd	(%r13,%r9,8), %xmm1
	movsd	%xmm0, (%r13,%r9,8)
	movsd	%xmm1, (%r13,%r15,8)
	addq	$1, %rbx
	jmp	.Lswap_loop
.Lswap_done:

.Lno_swap:
	# A[k*n+k] is the pivot (after swap if needed)
	# Compute A[k*n+k]
	movq	%r11, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm0	# pivot = A[k*n+k]

	# for i = k+1 to n-1: A[i*n+k] /= pivot
	movq	%r11, %rbx		# i = k
	addq	$1, %rbx		# i = k+1
	cmpq	%r12, %rbx
	jge	.Ldone_div
.Ldiv_loop:
	# A[i*n+k] /= A[k*n+k]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%r9,8)
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Ldiv_loop
.Ldone_div:

	# for i = k+1 to n-1:
	#   for j = k+1 to n-1:
	#     A[i*n+j] -= A[i*n+k] * A[k*n+j]
	movq	%r11, %rbx		# i = k
	addq	$1, %rbx		# i = k+1
	cmpq	%r12, %rbx
	jge	.Ldone_update
.Lupdate_i:
	# A[i*n+k]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm0	# A[i*n+k]

	movq	%r11, %r10		# j = k
	addq	$1, %r10		# j = k+1
	cmpq	%r12, %r10
	jge	.Lnext_i_update
.Lupdate_j:
	# A[k*n+j]
	movq	%r11, %r9
	imulq	%r12, %r9
	addq	%r10, %r9
	movsd	(%r13,%r9,8), %xmm1	# A[k*n+j]

	# A[i*n+j] -= A[i*n+k] * A[k*n+j]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r10, %r9
	mulsd	%xmm1, %xmm0	# xmm0 = A[i*n+k] * A[k*n+j]
	movsd	(%r13,%r9,8), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%r9,8)

	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lupdate_j
.Lnext_i_update:
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lupdate_i
.Ldone_update:

	# Next k
	addq	$1, %r11
	jmp	.Louter_loop

.Lzero_path:
	# If A[p*n+k] == 0.0 and info is 0, set info = k+1
	testq	%rax, %rax
	jnz	.Lskip_info
	movq	%r11, %rax
	addq	$1, %rax		# info = k+1
.Lskip_info:

	# For zero pivot, we still need to do the update
	# for i = k+1 to n-1:
	#   for j = k+1 to n-1:
	#     A[i*n+j] -= A[i*n+k] * A[k*n+j]
	# But if pivot is 0, the division was not done, so A[i*n+k] is unchanged.
	# The update still proceeds as per the code.

	movq	%r11, %rbx		# i = k
	addq	$1, %rbx		# i = k+1
	cmpq	%r12, %rbx
	jge	.Ldone_update_zero
.Lupdate_i_zero:
	# A[i*n+k]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r11, %r9
	movsd	(%r13,%r9,8), %xmm0	# A[i*n+k]

	movq	%r11, %r10		# j = k
	addq	$1, %r10		# j = k+1
	cmpq	%r12, %r10
	jge	.Lnext_i_update_zero
.Lupdate_j_zero:
	# A[k*n+j]
	movq	%r11, %r9
	imulq	%r12, %r9
	addq	%r10, %r9
	movsd	(%r13,%r9,8), %xmm1	# A[k*n+j]

	# A[i*n+j] -= A[i*n+k] * A[k*n+j]
	movq	%rbx, %r9
	imulq	%r12, %r9
	addq	%r10, %r9
	mulsd	%xmm1, %xmm0	# xmm0 = A[i*n+k] * A[k*n+j]
	movsd	(%r13,%r9,8), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13,%r9,8)

	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lupdate_j_zero
.Lnext_i_update_zero:
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lupdate_i_zero
.Ldone_update_zero:

	# Next k
	addq	$1, %r11
	jmp	.Louter_loop

.Ldone_outer:
.Ldone:
	# return info in rax
	popq	%r10
	popq	%r9
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size lu, .-lu

	.section .rodata
	.align 8
.Lzero:
	.long 0x00000000
	.long 0x00000000

	# Mask for fabs: clear the sign bit
	.align 8
.Lfabs_mask:
	.long 0x7fffffff
	.long 0x7fffffff
