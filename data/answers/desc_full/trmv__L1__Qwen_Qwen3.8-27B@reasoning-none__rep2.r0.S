	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n, rsi = L, rdx = x, rcx = y

	movq	%rsi, %r10		# L
	movq	%rdx, %r11		# x
	movq	%rcx, %r12		# y
	movq	%rdi, %r13		# n

	movq	$0, %r14		# i = 0
	cmpq	$0, %r13
	je	.Ldone

	.p2align 4
.Lrow_loop:
	# compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
	# L[i][j] is at L + (i*n + j) * 8
	# x[j] is at x + j*8

	# We'll iterate j from 0 to i
	movq	%r14, %r15		# r15 = j (loop counter)
	vxorpd	%ymm0, %ymm0		# accumulator (we'll use scalar adds for simplicity)
	# Actually, for scalar accumulation:
	vxorpd	%xmm0, %xmm0		# accumulator for the dot product
	movq	%r14, %r8		# r8 = i (for computing base address)

	# base address of row i: L + i*n*8
	# We need to compute i * n each iteration. That's a multiply.
	# L + i*n*8 = L + (i*n)*8

	movq	%r13, %r9
	imulq	%r14, %r9		# r9 = i * n
	leaq	(%r10, %r9, 8), %r9	# r9 = L + i*n*8 = pointer to L[i][0]

	jmp	.Lcheck_inner
.Linner_body:
	# j is in %r15
	# load L[i][j] from %r9 + j*8
	movq	%r15, %rax
	vmovsd	(%r9, %rax, 8), %xmm1	# xmm1 = L[i][j]
	vmovsd	(%r11, %rax, 8), %xmm2	# xmm2 = x[j]
	vmulpd	%xmm2, %xmm1		# xmm1 = L[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 += L[i][j] * x[j]

	incq	%r15
.Lcheck_inner:
	cmpq	%r14, %r15		# compare j with i
	jbe	.Linner_body		# if j <= i, continue

	# store result to y[i]
	movq	%r14, %rax
	vmovsd	%xmm0, (%r12, %rax, 8)

	incq	%r14
	cmpq	%r13, %r14
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv
