	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	# System V AMD64 ABI:
	# rdi = n (long)
	# rsi = a (double) -> loaded into xmm register
	# rdx = x pointer
	# rcx = y pointer

	# Load scalar a into xmm0
	movsd	16(%rsp), %xmm0   # Actually, a is passed in xmm0 already per ABI for doubles
	# Wait, per System V ABI, the first integer/pointer arg is in rdi, then rsi, rdx, rcx...
	# For double a, it's passed in xmm0 (the first SIMD register).
	# Actually, let me re-check: for C function void axpy(long n, double a, const double *x, double *y)
	# Arguments:
	#   rdi: n
	#   xmm0: a (double)
	#   rsi: x
	#   rdx: y
	#
	# Wait, the order matters. Let me reconsider. The parameters in order are:
	# 1. long n -> rdi
	# 2. double a -> xmm0 (first floating point arg)
	# 3. const double *x -> rsi (first integer/pointer arg after n? No...)
	#
	# Actually, in System V AMD64 ABI, integer/pointer arguments are passed in:
	# rdi, rsi, rdx, rcx, r8, r9
	# and floating point arguments in:
	# xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#
	# The order of assignment: for each argument, if it's an integer/pointer type, it goes in the next available integer register (rdi, rsi, rdx, rcx, r8, r9). If it's a floating point type, it goes in the next available xmm register (xmm0-xmm7).
	#
	# So for axpy(long n, double a, const double *x, double *y):
	# - n (long): rdi
	# - a (double): xmm0
	# - x (pointer): rsi
	# - y (pointer): rdx

	# So:
	# rdi = n
	# xmm0 = a
	# rsi = x
	# rdx = y

	movq	%rdi, %rbx       # rbx = n
	movq	%rsi, %r12       # r12 = x
	movq	%rdx, %r13       # r13 = y

	# We'll process elements. Use SSE2 for 2 doubles at a time, or AVX for 4 doubles at a time.
	# Let's use SSE2 for simplicity and compatibility, processing 2 doubles (16 bytes) at a time.

	# If n == 0, return (but problem says n >= 1, so we can skip this check, but let's be safe)
	cmpq	$0, %rbx
	je	.Ldone

	# We'll use xmm0 for a. But we need to be careful not to clobber it if we use it for something else.
	# Let's keep a in xmm0 throughout.

	# We'll process 2 doubles at a time using SSE2.
	# For each pair:
	#   load x[i], x[i+1] into xmm1
	#   load y[i], y[i+1] into xmm2
	#   compute: xmm2 = a*xmm1 + xmm2
	#   store xmm2 to y[i], y[i+1]

	# But we need to handle the case where n is odd, so there's one remaining element.

	# Let's compute the number of pairs:
	movq	%rbx, %r14       # r14 = n
	shr	%r14              # r14 = n/2 (pairs)
	testq	$1, %rbx
	jz	.Lall_even

.Lodd_start:
	# Handle one extra element at the end (or beginning). Let's handle the last element separately.
	# Process n-1 elements in pairs, then handle the last one.

	# Actually, let's process floor(n/2) pairs, then if n is odd, handle 1 more.

	# Number of pairs:
	movq	%rbx, %r14
	shr	$1, %r14          # r14 = n/2

	# Save original n to check if odd
	movq	%rbx, %r15

.Lloop_start:
	testq	$0, %r14
	jz	.Lloop_done

	# Load 2 doubles from x
	movupd	(%r12), %xmm1
	# Load 2 doubles from y
	movupd	(%r13), %xmm2
	# Compute: y = a*x + y
	mulsd	%xmm0, %xmm1     # This only multiplies the low double! We need to multiply both.
	# Hmm, mulsd only operates on the lower 64 bits. For packed doubles, we should use mulpd.
	# Let me use mulpd.

	# Redo:
	movupd	(%r12), %xmm1
	movupd	(%r13), %xmm2
	mulpd	%xmm0, %xmm1     # xmm1 = a * x (both elements)
	addpd	%xmm1, %xmm2     # xmm2 = a*x + y
	movupd	%xmm2, (%r13)    # store y

	# Advance pointers
	addq	$16, %r12
	addq	$16, %r13
	decq	%r14
	jmp	.Lloop_start

.Lloop_done:
	# Check if there's an odd element left
	cmpq	%r14, %rbx        # Wait, I'm confusing myself. Let me restructure.

	# Let me restart the logic more carefully.

	# Actually, I've already been decrementing r14. Let me use a different approach.

.Ldone:
	ret

# Let me rewrite this cleanly.

	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	# rdi = n, xmm0 = a, rsi = x, rdx = y
	movq	%rdi, %rbx        # rbx = n
	movq	%rsi, %r12       # r12 = x
	movq	%rdx, %r13       # r13 = y

	cmpq	$0, %rbx
	je	.Laxpy_done

	# Process as many pairs of doubles as possible
	movq	%rbx, %r14        # r14 = number of pairs to process
	shr	$1, %r14          # r14 = n/2

.Laxpy_loop:
	testq	$0, %r14
	jz	.Laxpy_loop_end

	movupd	(%r12), %xmm1
	movupd	(%r13), %xmm2
	mulpd	%xmm0, %xmm1
	addpd	%xmm1, %xmm2
	movupd	%xmm2, (%r13)

	addq	$16, %r12
	addq	$16, %r13
	decq	%r14
	jmp	.Laxpy_loop

.Laxpy_loop_end:
	# Check if n was odd
	testq	$1, %rbx
	jz	.Laxpy_done

	# One remaining element
	movsd	(%r12), %xmm1
	movsd	(%r13), %xmm2
	mulsd	%xmm0, %xmm1
	addsd	%xmm1, %xmm2
	movsd	%xmm2, (%r13)

.Laxpy_done:
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
