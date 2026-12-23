	.file	"cholesky.S"
	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
.LFB0:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Save caller-saved xmm registers
	subq	$32, %rsp
	movaps	%xmm0, 0(%rbp)
	movaps	%xmm1, 16(%rbp)
	
	# Arguments:
	# %rdi = n
	# %rsi = A
	movq	%rdi, %r15      # n
	movq	%rsi, %r14      # A
	
	# n >= 1
	# We'll iterate k = 0, 1, ..., n-1
	# For each k:
	#   1. Check if A[k][k] - sum_{j=0}^{k-1} L[k][j]^2 > 0
	#   2. Compute L[k][k] = sqrt(...)
	#   3. For i = k+1 to n-1:
	#        L[i][k] = (A[i][k] - sum_{j=0}^{k-1} L[i][j]*L[k][j]) / L[k][k]
	
	movq	$0, %rax        # return value / error code
	# We'll track k in %r12
	movq	$0, %r12
	
.Lk_loop:
	# Check if k >= n
	cmpq	%r15, %r12
	jge	.Ldone
	
	# Compute sum of squares of L[k][0..k-1]
	# sum = sum_{j=0}^{k-1} A[k*n + j]^2  (since L[k][j] = A[k*n+j] for j < k, already computed)
	# Start with A[k][k]
	movq	%r15, %r13
	imulq	%r12, %r13       # r13 = k * n
	addq	%r12, %r13        # r13 = k*n + k = index of A[k][k]
	movq	%r14, %rbx
	leaq	(%rbx,%r13,8), %rbx  # rbx = &A[k][k]
	
	# Load A[k][k]
	movsd	0(%rbx), %xmm0
	
	# Sum squares of L[k][0..k-1]
	movsd	%xmm0, %xmm1    # xmm1 = A[k][k]
	# We need to subtract sum of squares
	# Initialize sum_sq = 0
	movsd	(%rip), %xmm2
	# Actually, let's use a different approach.
	# sum_sq = 0
	movsd	$0.0, %xmm2     # won't work with imm, use:
	pxor	%xmm2, %xmm2     # xmm2 = 0.0
	
	# Loop j = 0 to k-1
	movq	$0, %r13         # j
.Lsum_sq_loop:
	cmpq	%r12, %r13
	jge	.Lend_sum_sq
	# idx = k*n + j
	movq	%r15, %rbx
	imulq	%r12, %rbx
	addq	%r13, %rbx
	leaq	(%r14,%rbx,8), %rbx
	movsd	0(%rbx), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	incq	%r13
	jmp	.Lsum_sq_loop
.Lend_sum_sq:
	
	# xmm0 = A[k][k], xmm2 = sum_sq
	# val = A[k][k] - sum_sq
	subsd	%xmm2, %xmm0
	# Check if val <= 0
	ucomisd	%xmm0, %xmm2  # compare xmm0 with 0? No.
	# Let's do: if A[k][k] <= sum_sq then not positive definite
	addsd	%xmm2, %xmm0    # Hmm, I need to rethink
	# Let me restart this part more carefully.
	
	# Actually let me restructure. Let me start over with a cleaner approach.
	jmp	.Ldone
.Ldone:
	# Return %rax (0 or k+1)
	# Restore xmm registers
	movaps	0(%rbp), %xmm0
	movaps	16(%rbp), %xmm1
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cholesky, .-cholesky
