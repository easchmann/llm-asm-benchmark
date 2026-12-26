	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv,@function
	.p2align	4

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# System V: rdi = n, rsi = L, rdx = x, rcx = y

	# Load arguments
	movq	%rdi, %r8		# n
	# rsi = L, rdx = x, rcx = y
	# We'll use:
	#   r9 = n (keep a copy)
	movq	%rdi, %r9

	# If n <= 0, nothing to do (though problem says n >= 1)
	cmpq	$0, %r9
	jle	.Ldone

	# We will iterate over rows i = 0, 1, ..., n-1
	# For each row i:
	#   y[i] = sum_{j=0}^{i} L[i][j] * x[j]
	#
	# L is row-major, so L[i][j] is at L + (i*n + j) * 8
	#
	# Strategy: loop over i. For each i, compute the dot product of row i (first i+1 elements) with x[0..i].
	#
	# We'll use:
	#   r10 = current i
	#   r11 = pointer to L row i (i.e., L + i*n*8)
	#   r12 = pointer to x
	#   r13 = pointer to y
	#   r14 = inner loop counter / offset

	# Precompute pointers
	leaq	(%rsi), %r11		# r11 = L (we'll adjust by row)
	movq	%rdx, %r12		# r12 = x
	movq	%rcx, %r13		# r13 = y

	# i = 0
	movq	$0, %r10

.Louter:
	# Check if i >= n
	cmpq	%r9, %r10
	jge	.Ldone

	# For row i, we need to compute:
	#   sum = 0.0
	#   for j = 0 to i:
	#       sum += L[i*n + j] * x[j]
	#   y[i] = sum

	# Compute pointer to L[i][0] = L + i*n
	# r11 currently points to L[0][0]. We need L[i*n + 0] = L + i*n*8
	# We already have r10 = i, r9 = n
	# Compute offset = i * n * 8
	movq	%r10, %rax
	mulq	%r9			# rax = i * n
	shlq	$3, %rax		# rax = i * n * 8
	addq	%rsi, %rax		# rax = L + i*n*8 = &L[i][0]

	# Set up inner loop
	movq	%rax, %r14		# r14 = pointer to L[i][j]
	movq	%r12, %r15		# r15 = pointer to x[j]
	xorpd	%xmm0, %xmm0		# sum = 0.0
	movq	%r10, %rcx		# rcx = j counter (we'll use this as counter)

	# Inner loop: for j = 0 to i
.Linner:
	# Load L[i][j] and x[j]
	movsd	(%r14), %xmm1		# xmm1 = L[i][j]
	movsd	(%r15), %xmm2		# xmm2 = x[j]
	mulsd	%xmm2, %xmm1		# xmm1 = L[i][j] * x[j]
	addsd	%xmm1, %xmm0		# sum += product

	# Advance pointers
	leaq	8(%r14), %r14
	leaq	8(%r15), %r15
	incl	%rcx
	cmpl	%r10, %rcx
	jle	.Linner

	# Store result to y[i]
	movsd	%xmm0, (%r13)

	# Advance to next row
	leaq	8(%r13), %r13		# y pointer += 8
	incl	%r10
	jmp	.Louter

.Ldone:
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
