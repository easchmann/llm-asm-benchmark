	.text
	.globl axpy
	.type axpy, @function

axpy:
	# void axpy(long n, double a, const double *x, double *y)
	# System V AMD64 ABI:
	#   rdi = n
	#   xmm0 = a
	#   rsi = x
	#   rdx = y

	# Check if n == 0
	testq	%rdi, %rdi
	jle	.Laxpy_end

	# Save call-saved registers we will use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rax
	pushq	%rcx
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	# Align stack to 16 bytes
	andq	$-16, %rsp

	# Save 'a' to stack (double)
	movsd	%xmm0, -8(%rsp)

	# Set up registers
	# r12 = n
	movq	%rdi, %r12
	# r13 = x pointer
	movq	%rsi, %r13
	# r14 = y pointer
	movq	%rdx, %r14

	# Load 'a' into xmm0 for use in loops
	movsd	-8(%rsp), %xmm0

	# Process in chunks of 4 doubles (32 bytes) using AVX
	# n / 4 chunks
	movq	%r12, %r8
	shrq	$2, %r8

	# Check if we can do AVX loop
	testq	%r8, %r8
	jle	.Laxpy_vec_end

.Laxpy_vec_loop:
	# Load 4 doubles from x
	vmovupd	(%r13), %ymm1
	# Load 4 doubles from y
	vmovupd	(%r14), %ymm2
	# ymm0 = a (already in xmm0, but need it in ymm0)
	# Actually xmm0 has a in lower 64 bits. We need a in all 4 lanes.
	# Use vduppd from xmm0 to ymm3
	vmovsd	%xmm0, %ymm3
	vduppd	%xmm0, %ymm3
	# ymm3 = a * x
	vmulpd	%ymm1, %ymm3, %ymm3
	# ymm3 = a*x + y
	vaddpd	%ymm2, %ymm3, %ymm3
	# Store back to y
	vmovupd	%ymm3, (%r14)

	# Advance pointers by 32 bytes
	addq	$32, %r13
	addq	$32, %r14
	subq	$1, %r8
	jnz	.Laxpy_vec_loop

.Laxpy_vec_end:
	# Remaining elements: n mod 4, which is in the lower 2 bits of r12
	# Compute number of remaining elements
	movq	%r12, %rcx
	andq	$3, %rcx

	# If rcx == 0, we're done
	testq	%rcx, %rcx
	jz	.Laxpy_end

	# Process remaining elements one by one or in pairs
	# For simplicity, process one at a time
.Laxpy_rem_loop:
	# Load x[r13]
	vmovsd	(%r13), %xmm1
	# Load y[r14]
	vmovsd	(%r14), %xmm2
	# xmm3 = a
	vmovsd	-8(%rsp), %xmm3
	# xmm3 = a * x
	vmulsd	%xmm1, %xmm3, %xmm3
	# xmm3 = a*x + y
	vaddsd	%xmm2, %xmm3, %xmm3
	# Store to y
	vmovsd	%xmm3, (%r14)

	# Advance pointers by 8 bytes
	addq	$8, %r13
	addq	$8, %r14
	subq	$1, %rcx
	jnz	.Laxpy_rem_loop

.Laxpy_end:
	# Restore stack
	leave

	# Restore registers
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%rcx
	popq	%rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	# Restore YMM registers (clear upper parts to be safe, though not strictly required)
	vzeroall
	ret

	.size axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
