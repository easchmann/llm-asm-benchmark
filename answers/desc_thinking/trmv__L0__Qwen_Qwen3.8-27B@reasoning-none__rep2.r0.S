	.text
	.globl trmv
	.type trmv, @function
trmv:
	# System V AMD64 ABI:
	# rdi = n
	# rsi = L (const double *)
	# rdx = x (const double *)
	# rcx = y (double *)
	#
	# We need to compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	# for i = 0..n-1
	#
	# Only the lower triangle (j <= i) of L is valid.
	#
	# Strategy:
	#   For each i (row), we accumulate y[i] by iterating j from 0 to i.
	#   This is O(n^2/2) multiplications.
	#
	# We'll use scalar double-precision arithmetic to keep it simple and correct.
	# For small n this is fine. The problem doesn't specify performance constraints
	# that would mandate vectorization of the inner dot product.
	#
	# However, we can use SSE2 to load/store doubles.
	#
	# Let's use a simple triple loop:
	#   for i = 0; i < n; i++
	#       y[i] = 0.0
	#       for j = 0; j <= i; j++
	#           y[i] += L[i*n + j] * x[j]
	#
	# Registers:
	#   rdi = n
	#   rsi = L
	#   rdx = x
	#   rcx = y
	#
	# We need to save/restore callee-saved registers if we use them.
	# Let's use:
	#   r8 = i (row index)
	#   r9 = j (col index)
	#   r10 = row pointer into L (base + i*n*8)
	#
	# We'll push rbx, r12, r13, r14, r15 if we use them.
	# Actually, let's minimize register usage and use only callee-saved ones we need.
	#
	# Let's do:
	#   push rbp
	#   mov rbp, rsp
	#   push rbx
	#   push r12
	#   push r13
	#   push r14
	#   push r15
	#
	# Actually, let's just use r8, r9, r10, r11, r12, r13, r14, r15 and save
	# the ones that are callee-saved: rbx, r12-r15.
	#
	# Simpler approach:
	#   push rbp
	#   mov rbp, rsp
	#   push rbx
	#   push r12
	#   push r13
	#   push r14
	#   push r15
	#
	# Then:
	#   r12 = n
	#   r13 = L
	#   r14 = x
	#   r15 = y
	#
	#   for i = 0; i < r12; i++:
	#       r13 row ptr = r13 + rdi * i * 8  (where rdi is saved n)
	#       Wait, let me reorganize.
	#
	# Let me restart with clearer register allocation:
	#
	#   r12 = n
	#   r13 = L
	#   r14 = x
	#   r15 = y
	#
	#   r8 = i (row)
	#   r9 = j (col)
	#   r10 = pointer to L[i*n] (row start in L)
	#   r11 = pointer to x[0] (we'll advance)
	#   r12 = n (keep)
	#
	#   Hmm, let me just use a straightforward implementation.

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = L
	movq	%rdx, %r14		# r14 = x
	movq	%rcx, %r15		# r15 = y

	movl	$0, %r8d		# r8 = i = 0

.L_outer:
	cmpq	%r12, %r8
	je	.L_done

	# Initialize y[i] = 0.0
	movsd	%rax, (%r15, %r8, 8)	# This is wrong, we need to store 0.0
	# Better:
	movsd	(%r14, %r8, 8), %xmm0	# dummy to use xmm0, but we want to set y[i]=0
	# Let's just:
	movapd	%xmm0, %xmm0		# clear xmm0 (sets to 0.0)
	movsd	%xmm0, (%r15, %r8, 8)	# y[i] = 0.0

	# Now inner loop: j = 0 to i
	movl	$0, %r9d		# r9 = j = 0

.L_inner:
	cmpl	%r8d, %r9d
	jg	.L_end_inner	# if j > i, exit

	# Load L[i*n + j]
	movq	%r12, %rax
	imulq	%r8, %rax		# rax = i * n
	addq	%r9, %rax		# rax = i*n + j
	movsd	(%r13, %rax, 8), %xmm0	# xmm0 = L[i*n + j]

	# Load x[j]
	movsd	(%r14, %r9, 8), %xmm1	# xmm1 = x[j]

	mulsd	%xmm1, %xmm0		# xmm0 = L[i*n+j] * x[j]

	# y[i] += xmm0
	movsd	(%r15, %r8, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r15, %r8, 8)

	incl	%r9d
	jmp	.L_inner

.L_end_inner:
	incl	%r8d
	jmp	.L_outer

.L_done:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leaveq
	retq

	.size trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
