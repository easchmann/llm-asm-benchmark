	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# System V ABI:
	# rdi = n (long)
	# rsi = x (const double *)
	# rdx = y (const double *)
	# Return value in xmm0

	movq	%rdi, %r8		# save n
	movq	%rsi, %rcx		# save x
	movq	%rdx, %rdx		# y is already in rdx

	# We'll accumulate in xmm0.
	# For simplicity and correctness, we can do a scalar loop.
	# But let's use SSE2 to process 2 doubles at a time when n is even,
	# and handle the remainder scalar.

	# Let's do a simple scalar loop first for clarity, since n >= 1.
	# Actually, let's use an unrolled loop for better performance, but keep it simple.

	# Let's try a vectorized approach with 4 doubles per iteration (using SSE2, 2 at a time, unroll by 2).
	# But to keep it robust, let's just do a simple scalar loop.
	# Given the constraints, a clean scalar loop is acceptable.

	# Actually, let me do a slightly optimized version:
	# - If n >= 4, process 4 at a time using two SSE loads/multiplies/adds
	# - Then handle remaining 0, 1, 2, or 3 elements scalar.

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	cmpq	$4, %r8
	jb	.Ldone_vec4

.Lvec4_loop:
	# Load 4 doubles from x (two 128-bit loads)
	movupd	(%rcx), %xmm1
	addq	$16, %rcx
	movupd	-16(%rcx), %xmm2

	# Load 4 doubles from y
	movupd	(%rdx), %xmm3
	addq	$16, %rdx
	movupd	-16(%rdx), %xmm4

	# Multiply and accumulate
	mulpd	%xmm3, %xmm1
	mulpd	%xmm4, %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0

	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvec4_loop

	# Now handle remaining 0-3 elements
	cmpq	$0, %r8
	je	.Lend

	# If n_remaining >= 2, do one SSE step
	cmpq	$2, %r8
	jb	.Lhandle_1

	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	# rcx and rdx need to advance by 16
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1:
	cmpq	$0, %r8
	je	.Lend
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend:
	# Add the low and high parts of the 128-bit accumulator
	unpcklpd	%xmm0, %xmm0
	movhpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm0
	movsd	%xmm0, %xmm0

	ret

.Ldone_vec4:
	# n < 4, handle scalar
	cmpq	$0, %r8
	je	.Lend2
	# n is 1, 2, or 3
	cmpq	$2, %r8
	jb	.Lhandle_1b
	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1b:
	cmpq	$0, %r8
	je	.Lend2
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend2:
	# For the case where we never entered vec4 loop, xmm0 was zeroed
	# So we need to add the low/high parts
	unpcklpd	%xmm0, %xmm0
	movhpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm0
	movsd	%xmm0, %xmm0

	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
