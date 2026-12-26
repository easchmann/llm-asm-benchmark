	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V ABI:
	# rdi = n
	# xmm0 = a
	# rsi = x

	movq	%rsi, %r8		# r8 = pointer to x
	movq	%rdi, %rcx		# rcx = n (loop counter)
	# xmm0 = a

	# Check if n <= 0, just return
	cmpq	$0, %rcx
	jle	.Ldone

	# Handle unaligned prefix: process one at a time until 16-byte aligned
	# If x is not 16-byte aligned, process elements until it is
	movq	%r8, %rax
	andq	$15, %rax
	je	.Laligned_start

.Lunalign_loop:
	cmpq	$0, %rcx
	jle	.Ldone
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	# Check if now aligned
	movq	%r8, %rax
	andq	$15, %rax
	jne	.Lunalign_loop
	jmp	.Laligned_start

.Laligned_start:
	# Now x is 16-byte aligned. Process 2 doubles at a time with SSE2.
	cmpq	$2, %rcx
	jl	.Lscalar_tail

.Lsse_loop:
	movupd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movupd	%xmm1, (%r8)
	addq	$16, %r8
	subq	$2, %rcx
	cmpq	$2, %rcx
	jge	.Lsse_loop

.Lscalar_tail:
	# Process remaining 1 element
	testq	$1, %rcx
	jle	.Ldone

.Lscalar_tail_loop:
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	jne	.Lscalar_tail_loop

.Ldone:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
