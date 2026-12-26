	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n, rsi = L, rdx = x, rcx = y

	movq	%rdi, %r8		# r8 = n
	cmpq	$1, %r8
	jl	.Ldone			# n < 1, but spec says n>=1, still guard

	# We'll process the rows from bottom (i = n-1) down to 0.
	# For each row i, the number of elements is i+1.
	# 
	# For performance, we can handle a vector width of 4 doubles at a time.
	# But since the number of elements in row i is i+1, which varies, 
	# we'll just do a simple scalar loop for clarity, or a small unrolled loop.
	#
	# Let's do: for i from n-1 down to 0:
	#   sum = 0
	#   for j from 0 to i:
	#     sum += L[i*n + j] * x[j]
	#   y[i] = sum

	# We'll use the outer loop variable i going from n-1 down to 0.
	# r9 = i (current row index)
	# Let's iterate with i from n-1 down to 0.

	movq	%r8, %r9
	decq	%r9			# i = n - 1

.Lrow_loop:
	cmpq	$-1, %r9
	jl	.Ldone

	# Compute base of row i in L: L + i * n
	movq	%r9, %rax
	imulq	%r8, %rax		# rax = i * n
	addq	%rsi, %rax		# rax = &L[i][0]
	
	# x pointer: &x[0] = rdx (we'll index into it)
	# We need to sum L[i][j] * x[j] for j = 0 to i
	# That's i+1 terms.

	movq	%rdx, %r10		# r10 = x pointer
	movsd	(%r10), %xmm0	# x[0]
	movq	%rax, %r11		# r11 = L row pointer
	mulsd	(%r11), %xmm0	# xmm0 = L[i][0] * x[0]
	
	# Now for j = 1 to i:
	movq	%r9, %r12		# r12 = i (loop count for inner, j from 1 to i)
	movq	%rdx, %r13		# r13 = x base
	movq	%rax, %r14		# r14 = L row base

.Linner_loop:
	cmpq	$0, %r12
	jle	.Linner_done
	
	# j = i - r12 (we're counting down from i to 1)
	# Actually let's just use r12 as the remaining count.
	# Current j = i - (remaining after this iteration) ... let me restructure.
	
	# Let me use a forward loop instead.
	# Actually, let me redo this with a cleaner approach.
	
	# Let's start over with the inner loop properly.
	
	jmp	.Luse_forward

.Luse_forward:
	# Restart inner loop with forward counting
	# We already have xmm0 = L[i][0]*x[0]
	# Now j goes from 1 to i
	movq	$1, %r12		# j = 1
	cmpq	%r9, %r12
	jge	.Linner_done
	
	movq	%rdx, %r13		# r13 = x
	movq	%rax, %r14		# r14 = L row

.Linner_fwd:
	# Load x[j]
	movsd	(%r13, %r12, 8), %xmm1
	# Load L[i][j]
	movsd	(%r14, %r12, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	
	incq	%r12
	cmpq	%r9, %r12
	jle	.Linner_fwd

.Linner_done:
	# Store y[i]
	movq	%rcx, %r15
	movsd	%xmm0, (%r15, %r9, 8)
	
	decq	%r9
	cmpq	$-1, %r9
	jge	.Lrow_loop

.Ldone:
	ret

	.size trmv, .-trmv
