	.globl scal
	.text
scal:
	# System V: rdi = n, xmm0 = a, rsi = x
	# x is double*, so we scale by 8 bytes per element
	# We'll process 4 doubles per loop iteration (AVX2)
	# First handle the scalar part for alignment
	# n >= 1

	# Move pointer
	movq	%rsi, %rax
	# Check alignment: we want 32-byte alignment for vmovupd/ymm
	# But we can just use unaligned loads/stores, so no need for alignment handling
	# However, if n is small, just do scalar loop.
	
	# If n < 4, do scalar loop
	cmpq	$4, %rdi
	jl	.Lscalar

	# Vector loop: process blocks of 4
	# We will use ymm registers (4 doubles)
	# Broadcast a into ymm0
	vbroadcastsd	%xmm0, %ymm0
	movq	%rdi, %rcx
	shrq	$2, %rcx		# number of 4-element blocks
	testq	%rcx, %rcx
	je	.Lscalar_remainder	# if zero, go to remainder

	.Lvector_loop:
		# load 4 doubles
		vmovupd	(%rsi), %ymm1
		# multiply by a
		vmulpd	%ymm0, %ymm1, %ymm1
		# store back
		vmovupd	%ymm1, (%rsi)
		# advance
		addq	$32, %rsi
		decq	%rcx
		jne	.Lvector_loop

	# Remainder: n % 4 elements
.Lscalar_remainder:
	movq	%rdi, %rcx
	andq	$3, %rcx		# n % 4
	testq	%rcx, %rcx
	je	.Ldone

.Lscalar:
	# Scalar loop: process one at a time
	movq	%rdi, %rcx		# n
.Lscalar_loop:
	# load double
	movsd	(%rsi), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jne	.Lscalar_loop

.Ldone:
	ret

	.size	scal, .-scal
