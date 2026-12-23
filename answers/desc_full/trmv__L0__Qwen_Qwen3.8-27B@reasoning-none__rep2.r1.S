	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	movq	%rdi, %r11		# r11 = n

	testq	%r11, %r11
	jle	.Ldone

	# We'll iterate over i from 0 to n-1.
	# For each i, y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

	# Registers:
	# r11 = n
	# rsi = L (base)
	# rdx = x (base)
	# rcx = y (base)
	# r8 = i (row index)
	# We use xmm0 for accumulator, xmm1 for temp.

	movq	$0, %r8		# r8 = i = 0

.Lrow_loop:
	# Compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	# L[i*n + j] is at L + (i*n + j) * 8
	# x[j] is at x + j * 8

	# We'll iterate j from 0 to i
	movq	%r8, %r9		# r9 = j
	pxor	%xmm0, %xmm0	# accumulator = 0.0

.Lcol_loop:
	# j goes from 0 to r8 (inclusive)
	# Load L[i*n + j] = L + (i*n + j)*8
	# i*n = r8 * r11
	# So offset = (r8 * r11 + r9) * 8

	movq	%r8, %r10
	imulq	%r11, %r10		# r10 = i * n
	addq	%r9, %r10		# r10 = i * n + j
	leaq	(%rsi, %r10, 8), %rax  # rax = &L[i*n + j]
	movsd	(%rax), %xmm1

	# Load x[j]
	leaq	(%rdx, %r9, 8), %rax
	movsd	(%rax), %xmm2
	mulsd	%xmm2, %xmm1

	addsd	%xmm1, %xmm0

	incl	%r9
	cmpq	%r8, %r9
	jle	.Lcol_loop

	# Store y[i]
	movq	%r8, %r10
	leaq	(%rcx, %r10, 8), %rax
	movsd	%xmm0, (%rax)

	incl	%r8
	cmpq	%r11, %r8
	jl	.Lrow_loop

.Ldone:
	ret
	.size trmv, .-trmv
