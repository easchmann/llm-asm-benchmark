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

	# Check if n is small enough that we should just do scalar
	cmpq	$4, %rcx
	jle	.Lscalar_all

	# Handle unaligned prefix: process one at a time until 32-byte aligned
	# If x is not 32-byte aligned, process elements until it is
	movq	%r8, %rax
	andq	$31, %rax
	je	.Laligned_start

.Lunalign_loop:
	cmpq	$0, %rcx
	jle	.Ldone
	# Is current x 32-byte aligned?
	movq	%r8, %rax
	andq	$31, %rax
	je	.Laligned_start
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	jmp	.Lunalign_loop

.Laligned_start:
	# Now x is 32-byte aligned (or n is small). Process 4 doubles at a time with AVX2.
	cmpq	$4, %rcx
	jl	.Lscalar_tail

.Lavx2_loop:
	vmovupd	(%r8), %ymm0
	vmovupd	32(%r8), %ymm1
	vbroadcastsd	%xmm0, %ymm2
	vmulpd	%ymm0, %ymm2, %ymm0
	vmulpd	%ymm1, %ymm2, %ymm1
	vmovupd	%ymm0, (%r8)
	vmovupd	%ymm1, 32(%r8)
	addq	$64, %r8
	subq	$8, %rcx
	cmpq	$4, %rcx
	jge	.Lavx2_loop

.Lscalar_tail:
	# Process remaining elements scalar
	cmpq	$0, %rcx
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

.Lscalar_all:
	# Process all n elements scalar
	cmpq	$0, %rcx
	jle	.Ldone2

.Lscalar_all_loop:
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	jne	.Lscalar_all_loop

.Ldone2:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
