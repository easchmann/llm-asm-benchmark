	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V ABI:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (const double *)
	# %rdx = y (double *)
	#
	# We need to compute y[i] = a * x[i] + y[i] for i in [0, n)

	movq	%rdi, %rcx		# save n in rcx

	# Check if n is large enough to do vectorized work
	# We'll use 256-bit vectors (AVX2) to process 4 doubles at a time
	# and 128-bit vectors (SSE2) for 2 doubles if needed.

	# Threshold: let's vectorize if n >= 8 (two 256-bit iterations)
	cmpq	$8, %rcx
	jl	.Lscalar_start

	# Align pointers to 32-byte boundary? Not strictly necessary for correctness,
	# but can help performance. However, since n can be any value, let's just
	# handle the head unaligned, then aligned, then tail.
	#
	# Simpler approach: process elements from the start, handling alignment
	# by processing until both x and y are 32-byte aligned, then do vectorized
	# main loop, then handle remainder.

	# First, process elements until we reach 32-byte alignment for both x and y.
	# Actually, a simpler and robust approach: just do the scalar loop for small n,
	# and for larger n, do a simple vectorized loop without worrying about
	# alignment (unaligned loads/stores are fine on modern x86-64).

	# Let's use a simpler strategy:
	# 1. If n < 4, do scalar.
	# 2. Otherwise, do vectorized loop processing 4 elements at a time using
	#    256-bit vectors, then handle remaining 1-3 elements with scalar.

	cmpq	$4, %rcx
	jl	.Lscalar_only

	# Vectorized path for n >= 4
	# We'll process 4 doubles at a time with YMM registers.

	# Save a in a register
	movapd	%xmm0, %xmm1		# xmm1 = a (we'll broadcast)

.Lvec_loop:
	# Load 4 doubles from x (256-bit)
	vmovupd	%xmm1, %ymm2		# ymm2 = [a, a, a, a]
	vmovupd	0(%rsi), %ymm3	# ymm3 = x[i..i+3]
	vmulpd	%ymm2, %ymm3		# ymm3 = a * x[i..i+3]
	vaddpd	0(%rdx), %ymm3, %ymm4  # ymm4 = y[i..i+3] + a*x[i..i+3]
	vmovupd	%ymm4, 0(%rdx)	# store back to y

	addq	$32, %rsi			# x += 32 (4 doubles * 8 bytes)
	addq	$32, %rdx			# y += 32
	subq	$4, %rcx			# n -= 4

	cmpq	$4, %rcx
	jge	.Lvec_loop

	# Now rcx is 0, 1, 2, or 3 remaining elements
.Ltail:
	cmpq	$0, %rcx
	je	.Ldone

	# Handle remaining 1-3 elements with scalar
.Lscalar_tail:
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm6
	vaddsd	(%rdx), %xmm6, %xmm7
	vmovsd	%xmm7, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	cmpq	$0, %rcx
	jne	.Lscalar_tail

.Ldone:
	ret

	# Scalar-only path for n < 4
.Lscalar_only:
.Lscalar_loop_small:
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm6
	vaddsd	(%rdx), %xmm6, %xmm7
	vmovsd	%xmm7, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	cmpq	$0, %rcx
	jne	.Lscalar_loop_small
	jmp	.Ldone

	# Scalar start for n < 8 but >= 4 was redirected above.
	# Actually, let's reconsider the flow. Let me restructure.

.Lscalar_start:
	# n < 8, handle all scalar
	cmpq	$0, %rcx
	je	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm6
	vaddsd	(%rdx), %xmm6, %xmm7
	vmovsd	%xmm7, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	cmpq	$0, %rcx
	jne	.Lscalar_loop
	jmp	.Ldone

	.size axpy, .-axpy
	.ident "GCC: (x86_64) 12.0.0"
