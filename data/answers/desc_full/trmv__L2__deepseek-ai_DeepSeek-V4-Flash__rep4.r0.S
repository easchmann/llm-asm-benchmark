	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %r15		# n
	movq	%rsi, %r12		# L base
	movq	%rdx, %r13		# x base
	movq	%rcx, %r14		# y base

	# Initialize y[0..n-1] = 0
	xorl	%eax, %eax
	leaq	(%r14), %rdi
	movq	%r15, %rcx
	cmpq	$0, %rcx
	je	.skip_zero
	pxor	%xmm0, %xmm0
zero_loop:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	zero_loop
.skip_zero:

	# Outer loop: i = 0 .. n-1
	xorq	%r8, %r8		# i
outer_loop:
	# sum = 0.0
	pxor	%xmm1, %xmm1		# accumulator scalar

	# Inner loop: j = 0 .. i
	xorq	%r9, %r9		# j

	cmpq	%r8, %r9
	jg	.store_row		# if j > i, done

inner_loop:
	# L[i*n + j]
	movq	%r8, %rax
	imulq	%r15, %rax
	addq	%r9, %rax
	leaq	(%r12,%rax,8), %r10	# &L[i*n+j]

	# x[j]
	leaq	(%r13,%r9,8), %r11	# &x[j]

	# Load values
	movsd	(%r10), %xmm2		# L[i][j]
	movsd	(%r11), %xmm3		# x[j]

	# sum += L[i][j] * x[j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	incq	%r9
	cmpq	%r8, %r9
	jle	inner_loop

.store_row:
	# y[i] = sum
	leaq	(%r14,%r8,8), %rax
	movsd	%xmm1, (%rax)

	incq	%r8
	cmpq	%r15, %r8
	jl	outer_loop

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	trmv, .-trmv
