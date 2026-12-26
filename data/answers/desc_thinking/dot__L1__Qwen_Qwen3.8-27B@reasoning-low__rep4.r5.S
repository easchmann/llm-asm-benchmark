	.globl dot
	.type dot, @function

dot:
	# %rdi = n, %rsi = x, %rdx = y
	vmovapd	%ymm0, %ymm0			# accumulator = 0

	movq	%rdi, %rcx
	andq	$3, %rcx				# rcx = n & 3 (remainder: 0-3)
	shrq	$2, %rdi				# rdi = n >> 2 (groups of 4)

.Lmain:
	vmovupd	(%rsi), %ymm1
	vmulpd	(%rdx), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rdi
	jnz	.Lmain

	# Horizontal sum of ymm0 = [a, b, c, d] -> a+b+c+d
	vpermilpd	$0x5, %ymm0, %ymm0, %ymm1	# ymm1 = [b, a, d, c]
	vaddpd	%ymm1, %ymm0, %ymm0		# ymm0 = [a+b, a+b, c+d, c+d]
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = [c+d, c+d]
	addsd	%xmm1, %xmm0			# xmm0 low = (a+b) + (c+d)

	# Handle remainder (0-3 elements)
	testq	%rcx, %rcx
	je	.Ldone

	movsd	(%rsi), %xmm2
	mulsd	(%rdx), %xmm2
	addsd	%xmm2, %xmm0
	decq	%rcx
	je	.Ldone

	addq	$8, %rsi
	addq	$8, %rdx

	movsd	(%rsi), %xmm2
	mulsd	(%rdx), %xmm2
	addsd	%xmm2, %xmm0
	decq	%rcx
	je	.Ldone

	addq	$8, %rsi
	addq	$8, %rdx

	movsd	(%rsi), %xmm2
	mulsd	(%rdx), %xmm2
	addsd	%xmm2, %xmm0

.Ldone:
	vzeroupper
	ret

.size dot, .-dot
