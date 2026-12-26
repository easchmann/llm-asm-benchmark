	.text
	.globl scal
	.type scal, @function
scal:
	# System V ABI: rdi = n, xmm0 = a, rsi = x

	# Early exit if n <= 0
	testq	%rdi, %rdi
	jle	.Ldone

	# Set up loop counter
	xorq	%rcx, %rcx          # i = 0

	# Check if we can process 4 elements at a time
	# We require n >= 4 for the vectorized path
	movq	%rdi, %rdx
	andq	$-4, %rdx           # rdx = (n / 4) * 4
	jz	.Lscalar            # if n < 4, do scalar loop

.Lvector:
	# rcx is the vector index (0, 4, 8, ...)
	vmovupd	(%rsi, %rcx, 8), %ymm1   # ymm1 = x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm2      # ymm2 = a * x[i..i+3] (broadcast will happen)
	vbroadcastsd	%xmm0, %ymm3     # broadcast a to all 4 lanes
	vmulpd	%ymm3, %ymm1, %ymm2      # ymm2 = a * x[i..i+3]
	vmovupd	%ymm2, (%rsi, %rcx, 8)   # x[i..i+3] = ymm2

	addq	$4, %rcx
	cmpq	%rdx, %rcx
	jl	.Lvector

	# Handle remaining elements scalar-wise
	cmpq	%rdi, %rcx
	je	.Ldone

.Lscalar:
	# rcx is the start of remaining elements
.Lsloop:
	movsd	(%rsi, %rcx, 8), %xmm1   # xmm1 = x[i]
	mulsd	%xmm0, %xmm1             # xmm1 = a * x[i]
	movsd	%xmm1, (%rsi, %rcx, 8)   # x[i] = xmm1

	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lsloop

.Ldone:
	ret

	.size scal, .-scal

	# Mark stack as non-executable
	.section .note.GNU-stack, "", @progbits
