	.text
	.globl	atax
	.type	atax, @function
atax:
	# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save arguments
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8, %rbx		# y
	movq	%r9, %r10		# tmp (r10 is not callee-saved, but we won't call anything)

	# Zero out y[0..n-1]
	movq	$0, %rcx
.Lzero_y_loop:
	cmpq	%r13, %rcx
	jge	.Lzero_y_end
	movsd	$0.0, %xmm0
	movsd	%xmm0, (%rbx,%rcx,8)
	incl	%rcx
	jmp	.Lzero_y_loop
.Lzero_y_end:

	# Main loop: for i = 0 to m-1
	movq	$0, %r11		# i
.Louter_loop:
	cmpq	%r12, %r11
	jge	.Ldone

	# Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
	# A base: r14, x base: r15, tmp base: r10
	movsd	$0.0, %xmm0		# accumulator
	movq	$0, %rcx		# j = 0
.Ldot_loop:
	cmpq	%r13, %rcx
	jge	.Ldot_done

	# A[i*n + j] address: r14 + (r11*r13 + rcx)*8
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax			# * 8
	addq	%r14, %rax		# &A[i*n+j]

	movsd	(%rax), %xmm1
	movsd	(%r15,%rcx,8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incl	%rcx
	jmp	.Ldot_loop
.Ldot_done:

	# Store tmp[i]
	movsd	%xmm0, (%r10,%r11,8)

	# Update y[j] += A[i*n+j] * tmp[i] for j = 0..n-1
	movq	$0, %rcx
.Lupdate_y_loop:
	cmpq	%r13, %rcx
	jge	.Lupdate_y_done

	# A[i*n + j] address
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	addq	%r14, %rax

	movsd	(%rax), %xmm1
	mulsd	%xmm0, %xmm1		# A[i*n+j] * tmp[i]
	addsd	(%rbx,%rcx,8), %xmm1	# + y[j]
	movsd	%xmm1, (%rbx,%rcx,8)	# y[j] = result

	incl	%rcx
	jmp	.Lupdate_y_loop
.Lupdate_y_done:

	incl	%r11
	jmp	.Louter_loop
.Ldone:

	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	atax, .-atax
	.section .note.GNU-stack, "", @progbits
