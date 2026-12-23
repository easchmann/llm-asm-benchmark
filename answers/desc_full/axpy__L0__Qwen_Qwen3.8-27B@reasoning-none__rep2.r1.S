	.text
	.globl axpy
	.type axpy, @function

axpy:
	# void axpy(long n, double a, const double *x, double *y)
	# System V AMD64 ABI:
	#   rdi = n
	#   xmm0 = a
	#   rsi = x
	#   rdx = y

	# Check if n == 0
	testq	%rdi, %rdi
	jle	.Laxpy_end

	# r8 = n
	movq	%rdi, %r8

	# rcx = n rounded down to even
	movq	%r8, %rcx
	andq	$-2, %rcx

	# xmm0 holds 'a' throughout. We'll use xmm1, xmm2, xmm3 as temporaries.

	# Vector loop: process 2 doubles at a time
.Laxpy_vec_loop:
	testq	%rcx, %rcx
	jle	.Laxpy_vec_end

	# Load 2 doubles from x[rsi]
	movapd	(%rsi), %xmm1
	# Load 2 doubles from y[rdx]
	movapd	(%rdx), %xmm2
	# xmm3 = a
	movapd	%xmm0, %xmm3
	# xmm3 = a * x
	mulpd	%xmm1, %xmm3
	# xmm3 = a*x + y
	addpd	%xmm2, %xmm3
	# Store back to y
	movapd	%xmm3, (%rdx)

	# Advance pointers by 2 doubles (16 bytes)
	addq	$16, %rsi
	addq	$16, %rdx
	subq	$2, %rcx

	jmp	.Laxpy_vec_loop

.Laxpy_vec_end:
	# Check if there's one remaining element (i.e., original n was odd)
	cmpq	%rcx, %r8
	jne	.Laxpy_end

	# Process one remaining double
	# Load x[rsi]
	movsd	(%rsi), %xmm1
	# Load y[rdx]
	movsd	(%rdx), %xmm2
	# Load a
	movsd	%xmm0, %xmm3
	# xmm3 = a * x
	mulsd	%xmm1, %xmm3
	# xmm3 = a*x + y
	addsd	%xmm2, %xmm3
	# Store to y
	movsd	%xmm3, (%rdx)

.Laxpy_end:
	ret

	.size axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
