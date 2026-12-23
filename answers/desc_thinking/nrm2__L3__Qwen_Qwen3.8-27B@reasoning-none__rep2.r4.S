	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# System V: %rdi = n, %rsi = x
	# Return value in %xmm0
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x pointer

	# Check if n <= 0
	cmpq	$0, %r12
	jle	.Ldone_nrm2

	# Compute n / 4 and n % 4 for AVX256 processing
	movq	%r12, %rbx
	movq	$4, %r14
	divq	%r14			# rax = n/4, rdx = n%4

	movq	%rax, %rbx		# rbx = number of full groups of 4
	movq	%rdx, %r15		# r15 = number of remaining elements (0-3)

	# Initialize accumulators to zero
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	movq	%r13, %r14		# r14 = current pointer

	# Main loop: process 4 doubles at a time
	# We use two accumulators to reduce dependency chain
.Lloop4:
	cmpq	$0, %rbx
	jle	.Lreduce

	# Load 4 doubles (256 bits)
	vmovupd	(%r14), %ymm2

	# Square them
	vmulpd	%ymm2, %ymm2, %ymm2

	# Add to accumulator
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$32, %r14
	decq	%rbx
	jmp	.Lloop4

.Lreduce:
	# Reduce ymm0 to a scalar sum in xmm0
	# ymm0 = [a, b, c, d]
	# Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a+c, b+d]

	# Add the two halves
	vmovapd	%xmm0, %xmm1
	vpermilpd	$1, %xmm1, %xmm1	# xmm1 = [b+d, b+d]
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [a+b+c+d, a+b+c+d]

	# Now handle tail elements (0-3 elements)
	movq	%r15, %rbx		# rbx = number of tail elements
	movq	%r14, %r12		# r12 = pointer to tail start
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2

.Ltail_loop:
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2

	vmovsd	(%r12), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r12
	decq	%rbx
	jmp	.Ltail_loop

.Lsqrt_nrm2:
	# Take square root
	vsqrtsd	%xmm0, %xmm0, %xmm0

	# Cleanup and return
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

.Ldone_nrm2:
	# n <= 0, return 0.0
	vxorps	%xmm0, %xmm0, %xmm0
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
