	.text
	.globl	cholesky
	.type	cholesky, @function

cholesky:
	# System V ABI: rdi = n, rsi = A
	# We need to save all general-purpose registers we use.
	# We'll use r12 = n, r13 = A (base pointer)
	# Let's think about the algorithm carefully.
	
	# We need to save callee-saved registers if we modify them:
	# rbp, r12, r13, r14, r15, rbx, rsp
	# We'll save rbp, r12, r13, r14, r15, rbx
	
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	# Set up our variables
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = A (base pointer)
	
	# j = 0
	movq	$0, %r14		# r14 = j (outer loop counter)
	
	jmp	.Louter_check
	
.Louter_loop:
	# j = r14
	# d = A[j * n + j]
	# Compute address: r13 + j * n + j
	movq	%r14, %rax
	imulq	%r12, %rax		# rax = j * n
	addq	%r14, %rax		# rax = j * n + j
	leaq	(%r13, %rax, 1), %rax	# rax = &A[j*n+j]
	movsd	(%rax), %xmm0		# xmm0 = d = A[j*n+j]
	
	# Inner loop for k = 0 to j-1: d -= A[j*n+k] * A[j*n+k]
	movq	$0, %r15		# r15 = k
	jmp	.Lk_check0
	
.Lk_body0:
	# k = r15
	# d -= A[j*n+k] * A[j*n+k]
	# Address for A[j*n+k]: r13 + j*n + k
	movq	%r14, %rax
	imulq	%r12, %rax		# rax = j*n
	addq	%r15, %rax		# rax = j*n + k
	leaq	(%r13, %rax, 1), %rax	# rax = &A[j*n+k]
	movsd	(%rax), %xmm1		# xmm1 = A[j*n+k]
	mulsd	%xmm1, %xmm1		# xmm1 = A[j*n+k] * A[j*n+k]
	subsd	%xmm1, %xmm0		# xmm0 = d -= ...
	
	incq	%r15
.Lk_check0:
	cmpq	%r14, %r15
	jl	.Lk_body0
	
	# Check if d > 0.0
	# Use ucomisd
	pxor	%xmm1, %xmm1		# xmm1 = 0.0
	ucomisd	%xmm1, %xmm0		# compare d with 0.0
	jbe	.Lnot_positive		# if d <= 0 or unordered, return j+1
	
	# d = sqrt(d)
	sqrtsd	%xmm0, %xmm0		# xmm0 = sqrt(d)
	
	# Store A[j*n+j] = d
	# Address: r13 + j*n + j
	movq	%r14, %rax
	imulq	%r12, %rax
	addq	%r14, %rax
	leaq	(%r13, %rax, 1), %rax
	movsd	%xmm0, (%rax)		# A[j*n+j] = d (sqrt)
	
	# Now for i = j+1 to n-1:
	#   s = A[i*n+j]
	#   for k = 0 to j-1: s -= A[i*n+k] * A[j*n+k]
	#   A[i*n+j] = s / d
	
	movq	%r14, %rax
	addq	$1, %rax		# rax = j+1
	movq	%rax, %r15		# r15 = i (inner loop over rows)
	
	jmp	.Li_check
	
.Li_body:
	# i = r15
	# s = A[i*n + j]
	movq	%r15, %rax
	imulq	%r12, %rax		# rax = i*n
	addq	%r14, %rax		# rax = i*n + j
	leaq	(%r13, %rax, 1), %rax
	movsd	(%rax), %xmm1		# xmm1 = s = A[i*n+j]
	
	# k loop: for k = 0 to j-1: s -= A[i*n+k] * A[j*n+k]
	movq	$0, %rbx		# rbx = k
	jmp	.Lk_check1
	
.Lk_body1:
	# k = rbx
	# s -= A[i*n+k] * A[j*n+k]
	# Address for A[i*n+k]:
	movq	%r15, %rax
	imulq	%r12, %rax		# rax = i*n
	addq	%rbx, %rax		# rax = i*n + k
	leaq	(%r13, %rax, 1), %rax
	movsd	(%rax), %xmm2		# xmm2 = A[i*n+k]
	
	# Address for A[j*n+k]:
	movq	%r14, %r8
	imulq	%r12, %r8		# r8 = j*n
	addq	%rbx, %r8		# r8 = j*n + k
	leaq	(%r13, %r8, 1), %r8
	movsd	(%r8), %xmm3		# xmm3 = A[j*n+k]
	
	mulsd	%xmm3, %xmm2		# xmm2 = A[i*n+k] * A[j*n+k]
	subsd	%xmm2, %xmm1		# xmm1 = s -= ...
	
	incq	%rbx
.Lk_check1:
	cmpq	%r14, %rbx
	jl	.Lk_body1
	
	# A[i*n+j] = s / d
	# xmm1 = s, xmm0 = d (sqrt value)
	divsd	%xmm0, %xmm1		# xmm1 = s / d
	
	# Store back to A[i*n+j]
	movq	%r15, %rax
	imulq	%r12, %rax
	addq	%r14, %rax
	leaq	(%r13, %rax, 1), %rax
	movsd	%xmm1, (%rax)
	
	incq	%r15
.Li_check:
	cmpq	%r12, %r15
	jl	.Li_body
	
	# End of i loop, increment j
	incq	%r14
.Louter_check:
	cmpq	%r12, %r14
	jl	.Louter_loop
	
	# Return 0
	xorl	%eax, %eax
	jmp	.Lepilogue
	
.Lnot_positive:
	# Return j + 1
	movq	%r14, %rax
	addq	$1, %rax
	
.Lepilogue:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cholesky, .-cholesky

	.section .note.GNU-stack,"",@progbits
