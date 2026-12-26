	.text
	.globl axpy
	.type axpy, @function
axpy:
	# void axpy(long n, double a, const double *x, double *y)
	# System V: rdi = n, xmm0 = a, rsi = x, rdx = y
	# We need to compute y[i] = a * x[i] + y[i] for i = 0..n-1

	movq	%rdi, %rax      # rax = n
	movsd	%xmm0, %xmm1   # xmm1 = a (save scalar)

	# Align pointers: x and y are double arrays.
	# We'll process 2 doubles per iteration using SSE2 (128-bit).
	# But first, let's handle alignment.
	# Actually, let's just process element by element or in chunks.
	# For efficiency, process 8 doubles at a time if aligned, but simpler: process 2 at a time.

	# Let's use a loop that processes as many elements as possible.
	# Since n is at least 1, we can do a simple loop.

	# Check if n is small enough that we can just do scalar loop
	# Or we can always use SIMD if aligned.

	# Simplest correct approach: scalar loop, or aligned SIMD.
	# Let's do: if n >= 8 and pointers are 16-byte aligned, process 8 at a time, then remainder.
	# But alignment check adds complexity. Let's just do 2-at-a-time SSE2 which is simple.

	# Actually, let's just do a scalar loop for clarity and correctness, 
	# then optimize if needed. But the problem allows SSE2/AVX/AVX2.
	# Let's use AVX2 to process 4 doubles per iteration when possible.

	# For now, let's do a straightforward SSE2 implementation processing 2 doubles at a time.
	# We need to handle the case where pointers might not be aligned.
	# Since x and y are double pointers from the caller, they might not be 16-byte aligned.

	# Let's just do scalar to keep it simple and correct:
	# For each i in 0..n-1: y[i] = a * x[i] + y[i]

	# But we can still use SSE2 for the multiply-add.
	# Let's load x[i] and y[i], compute a*x[i]+y[i], store to y[i].

	# Scalar approach:
	# while (n > 0) {
	#   n--;
	#   y[n] = a * x[n] + y[n];
	# }

	# But we can vectorize: process 4 elements at a time with AVX2 if possible.

	# Let's do: process as many 4-element chunks as possible, then handle remainder.
	# 4 doubles = 32 bytes, so need 32-byte alignment for AVX2.
	# If not aligned, process elements until aligned or until we run out.

	# Simpler: just use SSE2 to process 2 at a time, with scalar for the first few if needed.

	# I'll go with a clean scalar loop that uses SSE2 for the FMA-like operation:
	# mulsd a, x[i]; addsd y[i]

	movq	%rsi, %rcx      # rcx = x
	movq	%rdx, %r8       # r8 = y
	# rax = n, xmm1 = a

.Loop:
	cmpq	$0, %rax
	je	.Ldone

	# Process one element:
	movsd	(%rcx), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	(%r8), %xmm2
	movsd	%xmm2, (%r8)

	addq	$8, %rcx
	addq	$8, %r8
	decq	%rax
	jmp	.Loop

.Ldone:
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",%progbits
