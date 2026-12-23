	.text
	.globl dot
	.type dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	# Return result in xmm0

	# Compute n & -4 for vector loop
	movq	%rdi, %rax
	andq	$-4, %rax

	# Clear vector accumulator
	vxorps	%ymm0, %ymm0, %ymm0

	# Set up indices: rcx = 0 (vector loop index)
	movq	$0, %rcx

	# Vector loop: process 4 doubles at a time
1:
	cmpq	%rcx, %rax
	jge	2f

	# Load 4 doubles from x and y
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmovupd	(%rdx,%rcx,8), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0

	# Advance pointers and index
	addq	$4, %rcx
	addq	$32, %rsi
	addq	$32, %rdx
	jmp	1b

2:
	# Reduce ymm0: add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the two 64-bit lanes in the lower 128 bits
	vpermilpd	$0x01, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Now xmm0 has the sum of the first (n & -4) elements
	# rcx holds the number of vector elements processed (= n & -4)
	# We need to process the remaining (n - rcx) elements scalarly

	# Move x and y pointers to where they should be for scalar part
	# rsi and rdx have already advanced by rcx*8, so they point to the right place
	# rcx is the count of elements already done

	# Scalar loop for remaining elements
	cmpq	%rcx, %rdi
	jge	3f

4:
	# Load scalar elements
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rcx
	addq	$8, %rsi
	addq	$8, %rdx
	cmpq	%rcx, %rdi
	jl	4b

3:
	vzeroupper
	ret

	.size dot, .-dot
