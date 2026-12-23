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
	# r9 = j (col index)
	# r10 = temp for index computation
	# xmm0 for accumulator, xmm1 for L value, xmm2 for x value

	movq	$0, %r8		# r8 = i = 0

.Lrow_loop:
	# Compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	movq	$0, %r9		# r9 = j = 0
	pxor	%xmm0, %xmm0	# accumulator = 0.0

.Lcol_loop:
	# j goes from 0 to r8 (inclusive)
	# offset = (r8 * r11 + r9) * 8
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

	# Increment j (64-bit)
	addq	$1, %r9
	cmpq	%r8, %r9
	jle	.Lcol_loop

	# Store y[i]
	leaq	(%rcx, %r8, 8), %rax
	movsd	%xmm0, (%rax)

	# Increment i (64-bit)
	addq	$1, %r8
	cmpq	%r11, %r8
	jl	.Lrow_loop

.Ldone:
	ret
	.size trmv, .-trmv
