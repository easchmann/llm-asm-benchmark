	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V ABI:
	# rdi = n
	# xmm0 = a
	# rsi = x
	pushq	%rbp
	movq	%rsp, %rbp

	movq	%rsi, %r8		# r8 = pointer to x
	movq	%rdi, %rcx		# rcx = n (loop counter)
	# xmm0 = a

	# Check if n is small enough that we should just do scalar
	# For simplicity, we'll process elements. Let's use AVX2 to process 4 doubles at a time (32 bytes).
	# But first, handle any remainder at the end or beginning.
	
	# Actually, let's think about alignment. x might not be 32-byte aligned.
	# To keep it simple and correct, let's handle the case where x is not aligned by first processing elements one at a time until aligned, or just use scalar if n is small.
	
	# Let's use a simpler approach: process scalar until we can use SIMD, then SIMD, then scalar for the rest.
	# Or even simpler: just use scalar for small n, and for larger n, use SIMD with alignment handling.
	
	# Let me use a straightforward approach:
	# 1. If n <= 4, just do scalar multiply for all n elements.
	# 2. Otherwise, handle the beginning scalar until x is 32-byte aligned, then AVX2 loop, then scalar for the rest.
	
	# Check if n <= 4
	cmpl	$4, %rcx
	jle	.Lscalar_all

	# Handle unaligned prefix
	movq	%r8, %rax
	andq	$31, %rax
	cmpq	$0, %rax
	je	.Laligned_start
	# rax is the byte offset to alignment (0-31). We need to process (32 - offset) / 8 = 4 - offset/8 elements
	# Actually, to reach 32-byte alignment, we need to process (32 - offset) bytes if offset != 0, which is (32-offset)/8 doubles.
	# Let me compute: elements_needed = (32 - offset + 7) / 8... wait.
	# If offset = 1, we need 31 bytes = 3.875 doubles. But we can only process whole doubles.
	# Actually, to make the pointer 32-byte aligned, we need to advance by (32 - offset) bytes, but only if (32-offset) <= n*8.
	# Number of doubles to process = (32 - offset + 7) / 8 = (39 - offset) / 8... this is getting complicated.
	
	# Simpler: just process one at a time until aligned.
.Lunalign_loop:
	cmpq	$0, %rcx
	jle	.Ldone
	# Is current x 32-byte aligned?
	movq	(%r8), %rax
	andq	$31, %rax
	jne	.Lunalign_step
	je	.Laligned_start
.Lunalign_step:
	movsd	(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	addq	$8, %r8
	decq	%rcx
	jmp	.Lunalign_loop
.Laligned_start:

	# Now x is 32-byte aligned (or n==0). Process 4 doubles at a time with AVX2.
	cmpq	$4, %rcx
	jl	.Lscalar_tail
.Lavx2_loop:
	vmovupd	32(%r8), %ymm1
	vmovupd	(%r8), %ymm0
	vmulpd	%xmm0, %ymm1, %ymm2
	vmulpd	%xmm0, %ymm0, %ymm0
	vmovupd	%ymm2, 32(%r8)
	vmovupd	%ymm0, (%r8)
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
	popq	%rbp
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
	popq	%rbp
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
