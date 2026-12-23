	.text
	.globl dot
	.type dot, @function

dot:
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	# Return value in %xmm0 (double)

	# Save callee-saved registers
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	movq	%rsp, %rbp

	# Set up local pointers
	movq	%rdi, %r14		# r14 = n
	movq	%rsi, %r12		# r12 = x
	movq	%rdx, %r13		# r13 = y

	# Initialize vector accumulator to zero
	vxorpd	%ymm0, %ymm0, %ymm0

	# Main loop: process 4 doubles at a time using AVX2 (256-bit)
	# while n >= 4.
.Lloop4:
	cmpq	$4, %r14
	jl	.Ltail

	# Load and multiply 4 doubles: x[0..3] * y[0..3]
	vmovupd	0(%r12), %ymm1		# ymm1 = x[0..3]
	vmulpd	0(%r13), %ymm1, %ymm1	# ymm1 = x*y
	vaddpd	%ymm1, %ymm0, %ymm0	# ymm0 += x*y

	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	jmp	.Lloop4

.Ltail:
	# Handle remaining 1-3 elements
	testq	%r14, %r14
	jle	.Lsum_ymm

.Ltail_loop:
	vmovupd	0(%r12), %xmm1
	vmovupd	0(%r13), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	addq	$8, %r12
	addq	$8, %r13
	subq	$1, %r14
	testq	%r14, %r14
	jg	.Ltail_loop

.Lsum_ymm:
	# Horizontal sum of ymm0's 4 lanes
	# ymm0 = [a0, a1, a2, a3]
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a0+a2, a1+a3]
	# Now sum the two doubles in xmm0
	vmovhlps	%xmm0, %xmm0, %xmm0	# xmm0 = [a1+a3, a1+a3]
	vaddpd	%xmm0, %xmm0, %xmm0	# xmm0 = [a0+a2+a1+a3, ...]

	vzeroupper

	# Restore callee-saved registers
	leaveq
	ret

	.size dot, .-dot
