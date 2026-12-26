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

	# Check if n == 0 (though problem says n >= 1, but be safe)
	cmpq	$0, %r12
	jle	.Ldone_nrm2

	# We'll compute sum of squares using SSE2/AVX
	# Load 8 doubles at a time using AVX (256-bit, 8 doubles)
	# Actually, 256-bit YMM holds 8 doubles? No, 256 bits = 32 bytes = 4 doubles.
	# Wait: 64-bit double, so 256 bits = 32 bytes = 4 doubles.
	# Let me reconsider: YMM0 is 256 bits = 32 bytes = 4 doubles.
	
	# Strategy:
	# 1. Process in chunks of 8 using AVX (2 YMM registers)
	# 2. Handle remaining elements
	# 3. Sum the partial sums
	# 4. Take square root

	# Let's use a simpler approach: iterate and accumulate
	# But for better performance, use vectorization.

	# Approach with AVX:
	# - Use 4 accumulators for 8 doubles at a time
	# - Each YMM register holds 4 doubles
	# - Multiply element-wise, then add to accumulator
	# - At the end, sum up all elements in accumulators

	# Let me think more carefully. We have n doubles. We want sum of x[i]^2.
	
	# Simple but reasonably efficient:
	# Process 8 elements at a time using two YMM registers
	# Keep an accumulator for the sum (scalar or vector)
	
	# Actually, let's do:
	# - If n < 8, handle scalarly
	# - Else process in groups of 8
	
	# Let me use a cleaner vectorized approach:
	# Use 4 YMM accumulators to reduce latency
	# Process 16 elements at a time (4 * 4)
	
	# But let's keep it simpler: process 8 at a time with 2 YMM accumulators
	# and a scalar sum
	
	# Even simpler: just use scalar loop for clarity, or basic SSE2
	
	# Let's do a reasonable AVX implementation:
	# - Handle tail first (n mod 8)
	# - Then process in chunks of 8
	
	movq	%r12, %rbx		# rbx = remaining count
	movq	$8, %r14
	divq	%r14			# rax = n/8, rdx = n%8
	
	movq	%rax, %rbx		# rbx = number of full groups of 8
	movq	%rdx, %r15		# r15 = number of remaining elements (0-7)

	# Initialize accumulators to zero
	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	
	movq	%r13, %r14		# r14 = pointer to x (start)
	
	# Process full groups of 8
	# For each group:
	#   load x[0..3] into ymm2
	#   load x[4..7] into ymm3
	#   ymm2 *= ymm2
	#   ymm1 += ymm2
	#   ymm3 *= ymm3
	#   ymm1 += ymm3 (or use another accumulator)
	
	# Let me use 4 accumulators to reduce dependency chains
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	
.Lloop8_nrm2:
	cmpq	$0, %rbx
	jle	.Ltail_nrm2
	
	# Load 4 doubles
	vmovupd	(%r14), %ymm0
	vmovupd	24(%r14), %ymm1
	
	# Square them
	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm1, %ymm1
	
	# Add to accumulators
	vaddpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm3, %ymm3
	
	addq	$32, %r14
	decq	%rbx
	jmp	.Lloop8_nrm2
	
.Ltail_nrm2:
	# Now sum up the 4 YMM accumulators
	# ymm2 and ymm3 each have 4 doubles that need to be summed
	# First, sum ymm2: horizontal add
	# Then sum ymm3: horizontal add
	# Then add the two results
	
	# For ymm2 (4 doubles): add upper 128 bits to lower 128 bits, then sum
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2	# xmm2 now has [s0+s2, s1+s3] where si are ymm2 elements
	vextractf128	$1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2	# xmm2 now has sum of ymm2
	
	# For ymm3
	vextractf128	$1, %ymm3, %xmm1
	vaddpd	%xmm1, %xmm3, %xmm3
	vextractf128	$1, %xmm3, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3	# xmm3 now has sum of ymm2 + ymm3
	
	# Now handle tail elements (0-7 elements)
	movq	%r15, %rbx		# rbx = number of tail elements
	movq	%r14, %r12		# r12 = pointer to tail start
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2
	
.Ltail_loop:
	cmpq	$0, %rbx
	jle	.Lsqrt_nrm2
	
	vmovsd	(%r12), %xmm0
	vmulsd	%xmm0, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	addq	$8, %r12
	decq	%rbx
	jmp	.Ltail_loop

.Lsqrt_nrm2:
	# xmm3 has the sum of squares
	vsqrtsd	%xmm3, %xmm3, %xmm3
	vmovsd	%xmm3, %xmm0		# result in xmm0 (per System V, return in xmm0)
	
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
