# scal.S
# void scal(long n, double a, double *x)
# x[i] = a * x[i]

	.intel_syntax noprefix
	.text
	.globl scal
	.type scal, @function

scal:
	# System V calling convention:
	# rdi = n (first argument)
	# xmm0 = a (second argument)
	# rsi = x (third argument)

	# Use AVX for 4 doubles at once (ymm), but careful: n could be anything ≥ 1.
	# If we have AVX2, we can do 4 at a time; otherwise fallback to SSE2 with 2 at a time.

	# Check if AVX is available (we'll just presume it’s enabled by the OS).
	# We'll use a simple scalar loop for small n and vectorize for larger n.

	# We'll process in chunks of 4 if possible, tail handles remainder.

	# First, setup:
	# rcx = i (loop counter)
	xor	ecx, ecx

	# Check if we can do vectorized loop with 4 elements at a time.
	# If n < 4, just do scalar loop.
	cmp	rdi, 4
	jl	.Lscalar_loop

	# Prepare a broadcast of 'a' into ymm0
	vbroadcastsd	ymm0, xmm0

	# Main vectorized loop: process 4 elements per iteration
.Lvector_loop:
	# Load 4 doubles from x[i..i+3]
	vmovupd	ymm1, [rsi + rcx*8]
	# Multiply by a (broadcast)
	vmulpd	ymm1, ymm1, ymm0
	# Store back
	vmovupd	[rsi + rcx*8], ymm1
	# Increment i by 4
	add	rcx, 4
	# Continue while i+3 < n   (i.e., i < n-3)
	lea	rax, [rdi - 3]
	cmp	rcx, rax
	jl	.Lvector_loop

	# Handle remainder (0..3 elements left)
.Lscalar_loop:
	cmp	rcx, rdi
	jge	.Ldone
	# Load one double, multiply, store
	movsd	xmm1, [rsi + rcx*8]
	mulsd	xmm1, xmm0
	movsd	[rsi + rcx*8], xmm1
	inc	rcx
	jmp	.Lscalar_loop

.Ldone:
	ret
	.size scal, .-scal
