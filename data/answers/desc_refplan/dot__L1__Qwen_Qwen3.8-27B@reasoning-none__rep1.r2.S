	.text
	.globl dot
	.type dot, @function

dot:
	# rdi = n, rsi = x, rdx = y
	# Return double in xmm0

	movq	%rdi, %rcx		# rcx = n (original)

	# n & -4
	andq	$-4, %rdi		# rdi = n truncated to multiple of 4

	vpxorq	%ymm0, %ymm0, %ymm0	# ymm0 = 0 (accumulator)

	# Vector loop
.Lvec_loop:
	cmpq	%rdi, %rcx
	jge	.Lvec_done

	leaq	(%rsi, %rcx, 8), %rax
	leaq	(%rdx, %rcx, 8), %r8

	vmovupd	(%rax), %ymm1
	vmovupd	(%r8), %ymm2

	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm0 to scalar in xmm0
	# Add upper 128 bits to lower 128 bits
	vpermilpd	$0x0, %ymm0, %ymm1	# ymm1 = low 128 bits of ymm0 (duplicated)
	vpslldq	$8, %ymm0, %ymm2		# ymm2 = high 128 bits of ymm0 (shifted to low)
	vaddpd	%ymm2, %ymm1, %xmm0	# xmm0 = [s0+s2, s1+s3]

	# Now xmm0 has [s0+s2, s1+s3]
	# Add the two lanes
	vshufpd	$0x1, %xmm0, %xmm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Scalar loop for remaining elements
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone

	leaq	(%rsi, %rcx, 8), %rax
	leaq	(%rdx, %rcx, 8), %r8

	vmovsd	(%rax), %xmm1
	vmovsd	(%r8), %xmm2

	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size dot, .-dot
