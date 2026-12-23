	.text
	.globl dot
	.type dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	# Save n for later use in scalar loop
	movq	%rdi, %r8

	# Compute n & -4 for vector loop bound
	movq	%rdi, %rax
	andq	$-4, %rax

	# Zero the vector accumulator
	vxorps	%ymm0, %ymm0, %ymm0

	# Initialize index to 0
	movq	$0, %rcx

	# Vector loop: process 4 doubles at a time
	vect_loop:
	cmpq	%rax, %rcx
	jge	vect_done

	# Load x[i..i+3] and y[i..i+3]
	# Element size is 8 bytes, so offset = rcx * 8
	movq	%rcx, %rax
	shlq	$3, %rax

	vmovupd	(%rsi, %rax), %ymm1
	vmovupd	(%rdx, %rax), %ymm2

	# Multiply and add to accumulator
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	# Increment i by 4
	addq	$4, %rcx
	jmp	vect_loop

vect_done:
	# Reduce ymm0 to scalar in xmm0
	# Add upper 128 bits to lower 128 bits
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Now we have [sum_lo_lane0+sum_hi_lane0, sum_lo_lane1+sum_hi_lane1, garbage, garbage]
	# Add lane0 and lane1
	vshufpd $1, %xmm0, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Scalar loop for remaining elements
	cmpq	%r8, %rcx
	jge	done

	scalar_loop:
	cmpq	%r8, %rcx
	jge	done

	# Load x[i] and y[i]
	movq	%rcx, %rax
	shlq	$3, %rax

	vmovsd	(%rsi, %rax), %xmm1
	vmovsd	(%rdx, %rax), %xmm2

	# Multiply and add
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rcx
	jmp	scalar_loop

done:
	vzeroupper
	ret

	.size dot, .-dot
