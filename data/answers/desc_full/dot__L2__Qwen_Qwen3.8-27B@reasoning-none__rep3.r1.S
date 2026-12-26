	.text
	.globl dot
	.type dot, @function

dot:
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	# Return value in %xmm0 (double)

	# Initialize accumulators to zero
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovapd	%xmm0, %xmm1
	vmovapd	%xmm0, %xmm2
	vmovapd	%xmm0, %xmm3

	# Pointers
	movq	%rsi, %r12		# r12 = x
	movq	%rdx, %r13		# r13 = y
	movq	%rdi, %r14		# r14 = n

	# Main loop: process 4 doubles at a time using AVX2 (256-bit)
	# while n >= 4.
.Lloop4:
	cmpq	$4, %r14
	jl	.Ltail

	# Load and multiply 4 doubles: x[0..3] * y[0..3]
	vmovupd	0(%r12), %ymm0		# ymm0 = x[0..3]
	vmulpd	0(%r13), %ymm0, %ymm1	# ymm1 = ymm1 + x*y
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r14
	jmp	.Lloop4

.Ltail:
	# Handle remaining 1-3 elements
	testq	%r14, %r14
	jle	.Lsum_ymm

.Ltail_loop:
	movsd	0(%r12), %xmm4
	movsd	0(%r13), %xmm5
	vmulpd	%xmm5, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	addq	$8, %r12
	addq	$8, %r13
	subq	$1, %r14
	testq	%r14, %r14
	jg	.Ltail_loop

.Lsum_ymm:
	# Horizontal sum of ymm1's 4 lanes
	# ymm1 = [a0, a1, a2, a3]
	# Extract high 128 bits: [a2, a3]
	vextractf128 $1, %ymm1, %xmm4
	vaddpd	%xmm4, %xmm1, %xmm1	# xmm1 = [a0+a2, a1+a3]
	# Now sum the two doubles in xmm1
	vmovhlps	%xmm1, %xmm1, %xmm1	# xmm1 = [a1+a3, a1+a3]
	vaddpd	%xmm1, %xmm1, %xmm1	# xmm1 = [a0+a2+a1+a3, ...]
	# Move low double to xmm0 and add to existing scalar sum
	movsd	%xmm1, %xmm5
	vaddpd	%xmm5, %xmm0, %xmm0

	# Clean up
	vzeroupper
	ret

	.size dot, .-dot
