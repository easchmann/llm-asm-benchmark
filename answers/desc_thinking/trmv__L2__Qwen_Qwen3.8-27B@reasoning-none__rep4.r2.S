	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = n
	cmpq	$0, %r12
	jle	.Ldone

	movq	%rsi, %r15		# r15 = L
	movq	%rdx, %r13		# r13 = x
	movq	%rcx, %r14		# r14 = y

	movq	$0, %r8		# r8 = i (row index)

.Lrow_loop:
	cmpq	%r12, %r8
	jae	.Ldone

	# For row i = r8, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	# L[i*n+j] for j=0..i are contiguous: L + i*n*8 through L + i*n*8 + i*8
	# x[j] for j=0..i are contiguous: x through x + i*8

	# Compute base address of L[i][0] = L + i*n*8
	movq	%r8, %rax
	mulq	%r12		# rax = i * n
	shlq	$3, %rax		# rax = i * n * 8
	addq	%r15, %rax		# rax = &L[i][0]

	# Initialize accumulator
	pxor	%xmm1, %xmm1		# xmm1 = 0.0

	# Loop: for j = 0 to i
	movq	%r8, %rcx		# rcx = i (max j index)
	movq	%rax, %rdx		# rdx = ptr to L[i][0]
	movq	%r13, %r11		# r11 = ptr to x[0]

.Linner_loop:
	movsd	(%rdx), %xmm0		# xmm0 = L[i][j]
	movsd	(%r11), %xmm2		# xmm2 = x[j]
	mulsd	%xmm0, %xmm2		# xmm2 = L[i][j] * x[j]
	addsd	%xmm2, %xmm1		# xmm1 += L[i][j] * x[j]

	addq	$8, %rdx
	addq	$8, %r11
	decq	%rcx
	jge	.Linner_loop

	# Store result to y[i]
	movq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax		# rax = &y[i]
	movsd	%xmm1, (%rax)

	incq	%r8
	jmp	.Lrow_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmv, .-trmv
