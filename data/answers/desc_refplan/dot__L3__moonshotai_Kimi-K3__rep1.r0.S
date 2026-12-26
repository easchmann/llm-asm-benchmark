	.text
	.globl	dot
	.type	dot, @function
dot:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (vector loop bound)
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = 4 partial sums = 0.0
	xorl	%ecx, %ecx		# i = 0

	# Vector loop: process 4 doubles per iteration
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	jmp	.Lvec

	# Horizontal reduction of ymm0 into the low lane of xmm0
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# fold 4 lanes into 2
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = high lane of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# fold into a single lane

	# Scalar loop: handle the remaining n % 4 elements
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
