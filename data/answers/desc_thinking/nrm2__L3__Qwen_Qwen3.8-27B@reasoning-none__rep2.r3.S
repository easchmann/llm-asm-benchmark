	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# x pointer

	# Check if n == 0
	cmpq	$0, %r12
	jle	.Ldone_nrm2

	# We'll compute sum of squares using AVX
	# YMM registers hold 4 doubles each (256 bits = 32 bytes)
	# Process 8 elements at a time using 2 YMM registers per iteration
	# Use 2 accumulators to reduce dependency chains

	movq	%r12, %rbx		# rbx = remaining count
	movq	$8, %r14
	divq	%r14			# rax = n/8, rdx = n%8

	movq	%rax, %rbx		# rbx = number of full groups of 8
	movq	%rdx, %r15		# r15 = number of remaining elements (0-7)

	# Initialize accumulators to zero
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	movq	%r13, %r14		# r14 = pointer to x (current position)

	# Process full groups of 8
	# For each group:
	#   load x[0..3] into ymm2
	#   load x[4..7] into ymm3
	#   ymm2 *= ymm2
	#   ymm0 += ymm2
	#   ymm3 *= ymm3
	#   ymm1 += ymm3

.Lloop8_nrm2:
	cmpq	$0, %rbx
	jle	.Ltail_nrm2

	# Load 4 doubles
	vmovupd	(%r14), %ymm2
	vmovupd	24(%r14), %ymm3

	# Square them
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm3, %ymm3

	# Add to accumulators
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	addq	$32, %r14
	decq	%rbx
	jmp	.Lloop8_nrm2

.Ltail_nrm2:
	# Now sum up the 2 YMM accumulators
	# Each YMM has 4 doubles. We need to reduce to a scalar.
	
	# For ymm0: 
	#   Add upper 128 bits to lower 128 bits
	#   Then add the two 64-bit halves
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	# xmm0 now has [s0+s2, s1+s3]
	
	# Add the two halves of xmm0
	vmovapd	%xmm0, %xmm2		# xmm2 = xmm0
	vpermilpd	$0, %xmm2, %xmm2	# shuffle to get [s1+s3, s1+s3]
	vaddpd	%xmm2, %xmm0, %xmm0	# xmm0 now has [s0+s2+s1+s3, s0+s2+s1+s3]
	vunpcklpd	%xmm0, %xmm0, %xmm0	# xmm0 low = sum of ymm0

	# For ymm1:
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1	# xmm1 now has [t0+t2, t1+t3]
	
	vmovapd	%xmm1, %xmm2		# xmm2 = xmm1
	vpermilpd	$0, %xmm2, %xmm2	# shuffle to get [t1+t3, t1+t3]
	vaddpd	%xmm2, %xmm1, %xmm1	# xmm1 now has [t0+t2+t1+t3, t0+t2+t1+t3]
	vunpcklpd	%xmm1, %xmm1, %xmm1	# xmm1 low = sum of ymm1

	# Add the two partial sums
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 now has total sum

	# Now handle tail elements (0-7 elements)
	movq	%r15, %rbx		# rbx = number of tail elements
	movq	%r14, %r12		# r12 = pointer to tail start
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2

.Ltail_loop:
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2

	vmovsd	(%r12), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	addq	$8, %r12
	decq	%rbx
	jmp	.Ltail_loop

.Lsqrt_nrm2:
	# xmm0 has the sum of squares
	vsqrtsd	%xmm0, %xmm0, %xmm0

	# Cleanup and return
	vzeroupper
	movq	%rbp, %rsp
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
	movq	%rbp, %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.section .note.GNU-stack,"",@progbits
