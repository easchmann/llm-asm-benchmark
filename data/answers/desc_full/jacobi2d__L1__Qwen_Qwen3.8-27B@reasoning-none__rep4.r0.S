	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

jacobi2d:
	# rdi = tsteps
	# rsi = n
	# rdx = A
	# rcx = B

	movq	%rdi, %r11		# tsteps -> r11
	movq	%rsi, %r12		# n -> r12
	movq	%rdx, %rbx		# A -> rbx
	movq	%rcx, %r13		# B -> r13

	# compute n-2 (number of interior points per dimension)
	movq	%r12, %r14
	subq	$2, %r14		# r14 = n - 2
	cmpq	$0, %r14
	jle	.Ldone			# if n-2 <= 0, nothing to do (though n>=3 guaranteed)

	# r10 = n (for indexing)
	movq	%r12, %r10

.Ltstep_loop:
	# ---- Forward sweep: B = f(A) ----
	# i from 1 to n-2
	movq	$1, %r8		# i = 1
	movq	%rbx, %r9		# base_A = A
	movq	%r13, %r15		# base_B = B

.Lfwd_i_loop:
	# For this row i, j from 1 to n-2
	movq	$1, %r6		# j = 1
	# pointers to A[i], B[i]
	# A[i] = base_A + i * n * 8
	# we compute row offset: i * n
	movq	%r8, %rax
	imulq	%r10, %rax
	shlq	$3, %rax		# * 8
	leaq	(%rbx, %rax), %rdi	# rdi = &A[i]
	leaq	(%r13, %rax), %rcx	# rcx = &B[i]
	# A[i-1] row
	leaq	-8(%rdi), %rsi		# hmm, no. A[i-1] = A[i] - n*8
	# Let's recompute:
	# A[i-1] = base_A + (i-1)*n*8 = A[i] - n*8
	movq	%r10, %rax
	shlq	$3, %rax		# n * 8
	subq	%rax, %rdi		# now rdi = &A[i-1]
	# But we need &A[i] too. Let me restructure.

	# Let me redo:
	# rowptr_A[i] = base_A + i*n*8
	# rowptr_A[i-1] = rowptr_A[i] - n*8
	# rowptr_A[i+1] = rowptr_A[i] + n*8
	# rowptr_B[i] = base_B + i*n*8

	movq	%r8, %rax
	imulq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdi	# rdi = &A[i]
	leaq	(%r13, %rax), %rcx	# rcx = &B[i]
	movq	%r10, %rax
	shlq	$3, %rax
	subq	%rax, %rdi		# rdi -= n*8 -> &A[i-1]
	# No wait, we need &A[i] for the current row. Let me use separate registers.

	# Let me be more careful:
	# a_row_i = &A[i*n]
	# a_row_im1 = &A[(i-1)*n] = a_row_i - n*8
	# a_row_ip1 = &A[(i+1)*n] = a_row_i + n*8
	# b_row_i = &B[i*n]

	movq	%r8, %rax
	imulq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdi	# rdi = &A[i]
	leaq	(%r13, %rax), %rcx	# rcx = &B[i]

	movq	%r10, %rax
	shlq	$3, %rax		# n*8 in rax
	subq	%rax, %rdi		# rdi = &A[i] - n*8 = &A[i-1]
	# We lost &A[i]. Let me save it differently.

	# Actually let me just compute all three row pointers fresh:
	movq	%r8, %rax
	decq	%rax			# i-1
	imulq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r10	# r10 = &A[i-1]  (using r10 as temp, we'll reload n)

	movq	%r8, %rax
	imulq	%r12, %rax		# i * n
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r8	# r8 = &A[i] -- but r8 was i! Conflict.

	# Let me restructure with cleaner register usage:
	# Use r8 for loop index i, r6 for j
	# Compute pointers with scratch registers.

	# I'll restart the loop body with a cleaner approach.

	# Let me just write it out carefully:

	movq	$1, %r8		# i = 1
	movq	%r12, %r10	# r10 = n (keep a copy)

.Lfwd_i_loop_v2:
	# i is in r8
	# Compute &A[i-1], &A[i], &A[i+1], &B[i]

	# &A[i-1]: (i-1) * n * 8
	movq	%r8, %rax
	decq	%rax
	imulq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r11	# r11 = &A[i-1] -- conflict with tsteps in r11!

	# Ugh, r11 holds tsteps. Let me use different registers.
	# Let me reassign:
	# r11 = tsteps (must preserve)
	# r12 = n
	# r13 = B base
	# rbx = A base
	#
	# For the loops, I can use:
	# r8 = i
	# r6 = j
	# rax, rcx, rdx, rsi, rdi = scratch
	# r10, r11 (but r11 is tsteps!)
	#
	# So I have r10 and the scratch regs: rax, rcx, rdx, rsi, rdi
	# That's 6 general-purpose scratch registers.

	# Let me recompute with this constraint.

	movq	%r8, %rax
	decq	%rax			# i-1
	imulq	%r12, %rax		# (i-1)*n
	shlq	$3, %rax
	leaq	(%rbx, %rax), %r10	# r10 = &A[i-1]

	movq	%r8, %rax
	imulq	%r12, %rax		# i*n
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdi	# rdi = &A[i]
	leaq	(%r13, %rax), %rcx	# rcx = &B[i]

	movq	%r8, %rax
	incq	%rax			# i+1
	imulq	%r12, %rax		# (i+1)*n
	shlq	$3, %rax
	leaq	(%rbx, %rax), %rdx	# rdx = &A[i+1]

	# Now: r10 = &A[i-1], rdi = &A[i], rdx = &A[i+1], rcx = &B[i]
	# Loop over j = 1 to n-2

	movq	$1, %r6		# j = 1

.Lfwd_j_loop_v2:
	# j is in r6
	# Compute offset j*8
	movq	%r6, %rax
	shlq	$3, %rax		# rax = j*8

	# Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
	# A[i][j] = [rdi + rax]
	# A[i][j-1] = [rdi + rax - 8]
	# A[i][j+1] = [rdi + rax + 8]
	# A[i+1][j] = [rdx + rax]
	# A[i-1][j] = [r10 + rax]

	movsd	8(%rdi, %rax), %xmm0		# A[i][j-1]
	movsd	(%rdi, %rax), %xmm1		# A[i][j]
	movsd	16(%rdi, %rax), %xmm2		# A[i][j+1]
	movsd	(%rdx, %rax), %xmm3		# A[i+1][j]
	movsd	(%r10, %rax), %xmm4		# A[i-1][j]

	# sum = A[i][j-1] + A[i][j] + A[i][j+1] + A[i+1][j] + A[i-1][j]
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	# result = 0.2 * sum
	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	# Store to B[i][j] = [rcx + rax]
	movsd	%xmm0, (%rcx, %rax)

	# Increment j
	addq	$1, %r6
	cmpq	%r14, %r6		# compare j with n-2; we want j <= n-2
	jle	.Lfwd_j_loop_v2

	# Next i
	addq	$1, %r8
	cmpq	%r14, %r8		# compare i with n-2
	jle	.Lfwd_i_loop_v2

	# ---- Backward sweep: A = f(B) ----
	movq	$1, %r8		# i = 1

.Lbwd_i_loop:
	# i is in r8
	movq	%r8, %rax
	decq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %r10	# r10 = &B[i-1]

	movq	%r8, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %rdi	# rdi = &B[i]
	leaq	(%rbx, %rax), %rcx	# rcx = &A[i]  (we write A here)

	movq	%r8, %rax
	incq	%rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r13, %rax), %rdx	# rdx = &B[i+1]

	movq	$1, %r6		# j = 1

.Lbwd_j_loop:
	movq	%r6, %rax
	shlq	$3, %rax

	movsd	8(%rdi, %rax), %xmm0		# B[i][j-1]
	movsd	(%rdi, %rax), %xmm1		# B[i][j]
	movsd	16(%rdi, %rax), %xmm2		# B[i][j+1]
	movsd	(%rdx, %rax), %xmm3		# B[i+1][j]
	movsd	(%r10, %rax), %xmm4		# B[i-1][j]

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	movsd	.Lconst_0_2, %xmm1
	mulsd	%xmm1, %xmm0

	movsd	%xmm0, (%rcx, %rax)

	addq	$1, %r6
	cmpq	%r14, %r6
	jle	.Lbwd_j_loop

	addq	$1, %r8
	cmpq	%r14, %r8
	jle	.Lbwd_i_loop

	# Decrement tsteps
	decq	%r11
	cmpq	$0, %r11
	jg	.Ltstep_loop

.Ldone:
	ret

	.align 8
.Lconst_0_2:
	.long	0x3f4CCCCD		# low 32 bits of 0.2 (double)
	.long	0x3FF4CCCC		# high 32 bits of 0.2 (double)
