	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Return double in xmm0

	movq	%rdi, %rcx		# rcx = n (original)

	# n & -4
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n truncated to multiple of 4

	vxorpd	%xmm0, %xmm0, %xmm0	# xmm0 = 0 (will be part of ymm0)

	# Vector loop
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done

	# Compute addresses for x and y
	leaq	(%rsi, %rcx, 8), %r8    # r8 = x + 8*rcx
	leaq	(%rdx, %rcx, 8), %r9    # r9 = y + 8*rcx

	vmovupd	(%r8), %ymm1
	vmovupd	(%r9), %ymm2

	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm0 to scalar in xmm0
	# Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %ymm1	# ymm1 low = high 128 bits of ymm0
	vaddpd	%xmm0, %xmm1, %xmm1	# xmm1 = low128(ymm0) + high128(ymm0) = [s0+s2, s1+s3]

	# Now xmm1 has [s0+s2, s1+s3]
	# Add the two lanes
	vshufpd	$1, %xmm1, %xmm1, %xmm0	# xmm0 = [s1+s3, s0+s2]
	vaddpd	%xmm0, %xmm1, %xmm0		# xmm0 = [s0+s2+s1+s3, ...]

	# Scalar loop for remaining elements
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	# Compute addresses for x and y
	leaq	(%rsi, %rcx, 8), %r8    # r8 = x + 8*rcx
	leaq	(%rdx, %rcx, 8), %r9    # r9 = y + 8*rcx

	vmovsd	(%r8), %xmm1
	vmovsd	(%r9), %xmm2

	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size dot, .-dot
