	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y; result returned in xmm0
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = four zero partial sums
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector loop bound)
	xorl	%ecx, %ecx		# rcx = i = 0

.Lvec:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# ymm1 = x[i..] * y[i..]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate lanes
	addq	$4, %rcx
	jmp	.Lvec

.Lreduce:
	# sum the four lanes of ymm0 into the low lane of xmm0
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# two partial sums left
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 low lane = high element
	vaddsd	%xmm1, %xmm0, %xmm0	# scalar total in xmm0

.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper			# clear upper YMM state, xmm0 preserved
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
