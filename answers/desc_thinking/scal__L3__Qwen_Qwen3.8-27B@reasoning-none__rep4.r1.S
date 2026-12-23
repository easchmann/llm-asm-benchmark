	.text
	.globl	scal
	.type	scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V ABI:
	#   %rdi = n
	#   %xmm0 = a (double)
	#   %rsi = x (pointer)
	#
	# Multiply every element of x by a, in place.
	#
	# Strategy:
	# - Use AVX (256-bit) to process 4 doubles at a time
	# - Handle remainder with scalar operations
	#
	# Save callee-saved registers we use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Move arguments to callee-saved registers
	movq	%rdi, %r14		# r14 = n
	vmovapd	%xmm0, %xmm2		# xmm2 = a
	movq	%rsi, %rbx		# rbx = x pointer (we'll use this for indexing)

	# Compute n / 4 and n % 4
	movq	%r14, %r12
	andq	$3, %r12		# r12 = n % 4
	movq	%r14, %r13
	shrq	$r13, 2		# r13 = n / 4 (number of 4-element chunks)

	# Broadcast a to all 4 double elements in ymm3
	# First replicate within 128-bit: shufpd with imm8=0 makes both doubles equal to a
	vshufpd	$0, %xmm2, %xmm2
	# Now xmm2 has [a, a]
	# Create ymm3 with a in all 4 lanes
	vmovupd	%xmm2, %ymm3
	vinsertf128	$1, %xmm2, %ymm3, %ymm3

	# If r13 == 0 (no full chunks), skip the SIMD loop
	cmpq	$0, %r13
	jz	.Lskip_simd

.Lsimd_loop:
	# Process 4 doubles at a time
	# %rbx points to current position in x
	vmovupd	(%rbx), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	addq	$32, %rbx		# 4 doubles * 8 bytes = 32 bytes
	decq	%r13
	jnz	.Lsimd_loop

.Lskip_simd:
	# Now handle the remainder (r12 elements, 0-3)
	# %rbx now points to x + (n/4)*4 elements
	testq	%r12, %r12
	jz	.Ldone

.Lremainder_loop:
	vmulsd	%xmm2, (%rbx), %xmm1
	vmovsd	%xmm1, (%rbx)
	addq	$8, %rbx
	decq	%r12
	jnz	.Lremainder_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	scal, .-scal
