	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# System V AMD64 ABI:
	#   rdi = n
	#   rsi = L (const double *)
	#   rdx = x (const double *)
	#   rcx = y (double *)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments in callee-saved registers
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = L
	movq	%rdx, %rbx		# rbx = x
	movq	%rcx, %r15		# r15 = y

	# Outer loop: i from 0 to n-1
	movq	$0, %r13			# r13 = i

.Louter_check:
	cmpq	%r14, %r13		# if i >= n, done
	jge	.Ldone

.Louter_loop:
	# For row i:
	# y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

	# Compute base address of row i in L: L + i * n
	movq	%r13, %rax
	imulq	%r14, %rax		# rax = i * n
	leaq	(%r12, %rax, 8), %rax	# rax = &L[i][0]

	# Initialize accumulator to 0
	pxor	%xmm0, %xmm0		# xmm0 = 0.0

	# Inner loop: j from 0 to i
	movq	$0, %r11			# r11 = j

.Linner_check:
	cmpq	%r13, %r11		# if j > i, done
	jg	.Linner_done

.Linner_loop:
	# Load L[i*n + j] which is at rax + j*8
	movsd	(%rax, %r11, 8), %xmm1
	# Load x[j]
	movsd	(%rbx, %r11, 8), %xmm2
	# Multiply and accumulate
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%r11
	jmp	.Linner_check

.Linner_done:
	# Store y[i] = xmm0
	movsd	%xmm0, (%r15, %r13, 8)

	# Next row
	incq	%r13
	jmp	.Louter_check

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	movq	%rbp, %rsp
	popq	%rbp
	ret

	.size trmv, .-trmv
