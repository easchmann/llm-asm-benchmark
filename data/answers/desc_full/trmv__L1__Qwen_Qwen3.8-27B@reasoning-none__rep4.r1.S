	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n, rsi = L, rdx = x, rcx = y

	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r8		# r8 = n

	# Outer loop: i from n-1 down to 0
	movq	%r8, %rbx
	decq	%rbx			# rbx = i = n - 1

.Lrow_loop:
	cmpq	$-1, %rbx
	jl	.Ldone

	# Compute base of row i in L: L + i * n
	movq	%rbx, %rax
	imulq	%r8, %rax		# rax = i * n
	addq	%rsi, %rax		# rax = &L[i][0]

	# x base
	movq	%rdx, %r12		# r12 = x base

	# Initialize accumulator
	movsd	(%r12), %xmm0		# xmm0 = x[0]
	movq	%rax, %r13		# r13 = L row base
	mulsd	(%r13), %xmm0		# xmm0 = L[i][0] * x[0]

	# Inner loop: j from 1 to i
	movq	$1, %r14			# r14 = j
	cmpq	%rbx, %r14
	jge	.Linner_done

.Linner_fwd:
	# Load x[j]
	movsd	(%r12, %r14, 8), %xmm1
	# Load L[i][j]
	movsd	(%r13, %r14, 8), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incq	%r14
	cmpq	%rbx, %r14
	jle	.Linner_fwd

.Linner_done:
	# Store y[i]
	movq	%rcx, %r15
	movsd	%xmm0, (%r15, %rbx, 8)

	decq	%rbx
	cmpq	$-1, %rbx
	jge	.Lrow_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmv, .-trmv
