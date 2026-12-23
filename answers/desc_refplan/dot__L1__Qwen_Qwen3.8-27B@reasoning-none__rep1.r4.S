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

	vxorpd	%xmm0, %xmm0		# xmm0 = 0 (accumulator for scalar part initially)

	# Vector loop
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done

	leaq	(%rsi, %rcx, 8), %rdx_tmp
	leaq	(%rdx, %rcx, 8), %r8

	vmovupd	(%rdx_tmp), %ymm1
	vmovupd	(%r8), %ymm2

	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm0 to scalar in xmm0
	# Add upper 128 bits to lower 128 bits
	vextractf128	$1, %ymm0, %ymm1	# ymm1 = high 128 bits of ymm0
	vaddpd	%ymm0, %ymm1, %ymm1	# ymm1 = [s0+s2, s1+s3]
	vextractf128	$0, %ymm1, %xmm1	# xmm1 = [s0+s2, s1+s3] (lower 128 bits)

	# Now xmm1 has [s0+s2, s1+s3]
	# Add the two lanes
	vshufpd	$1, %xmm1, %xmm1, %xmm0	# xmm0 = [s1+s3, s0+s2]
	vaddpd	%xmm0, %xmm1, %xmm0		# xmm0 = [s0+s2+s1+s3, ...]

	# Scalar loop for remaining elements
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	leaq	(%rsi, %rcx, 8), %rdx_tmp
	leaq	(%rdx, %rcx, 8), %r8

	vmovsd	(%rdx_tmp), %xmm1
	vmovsd	(%r8), %xmm2

	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size dot, .-dot
