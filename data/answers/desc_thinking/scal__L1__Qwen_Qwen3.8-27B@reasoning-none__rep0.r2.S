	.text
	.globl scal
	.type scal, @function

scal:
	# System V ABI:
	#   %rdi = n (long)
	#   %xmm0 = a (double)
	#   %rsi = x (double*)
	#
	# We compute: x[i] = a * x[i] for i in 0..n-1
	#
	# Strategy:
	# - Use AVX to process 4 doubles at a time (32 bytes)
	# - Use scalar for remainder

	# Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rsp, %rbp

	# r12 = n
	movq	%rdi, %r12
	# r13 = x pointer
	movq	%rsi, %r13

	# We need to broadcast 'a' from xmm0 to ymm for vector operations.
	# vbroadcastsd can take an xmm operand: vbroadcastsd xmm0, ymm
	# Let's use ymm0 for the broadcasted 'a'

	vbroadcastsd %xmm0, %ymm0

	# Compute number of 4-double chunks we can process
	# n_chunks = n / 4
	movq	%r12, %r14
	shrq	$2, %r14
	# r14 = number of 4-element chunks

	# If n_chunks > 0, process them
	jz		.Lhandle_remainder

	# Process 4 doubles at a time
	# r14 = count of chunks remaining
.Lavx_loop:
	# Load 4 doubles from x
	# Use unaligned loads since we don't know alignment
	# r13 points to current position
	vmovupd	(%r13), %ymm1
	# Multiply by a (in ymm0)
	vmulpd	%ymm0, %ymm1, %ymm1
	# Store back
	vmovupd	%ymm1, (%r13)
	
	# Advance pointer by 32 bytes (4 doubles)
	leaq	32(%r13), %r13
	decq	%r14
	jnz		.Lavx_loop

	# After processing all full chunks, handle remainder
.Lhandle_remainder:
	# r12 = n
	# n % 4 = number of remaining elements
	movq	%r12, %rax
	andq	$3, %rax
	# rax = number of remaining elements (0 to 3)
	
	# Process remaining elements one by one
	jz		.Ldone_avx

.Lscalar_loop:
	# Load x[i]
	movsd	(%r13), %xmm1
	# Multiply by a (xmm0)
	mulsd	%xmm0, %xmm1
	# Store back
	movsd	%xmm1, (%r13)
	
	# Advance pointer by 8 bytes
	leaq	8(%r13), %r13
	decq	%rax
	jnz		.Lscalar_loop

.Ldone_avx:
	# Restore callee-saved registers
	leave
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size scal, .-scal
