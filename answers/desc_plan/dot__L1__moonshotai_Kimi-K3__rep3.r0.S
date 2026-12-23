	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y; result returned in xmm0
	vxorpd	%xmm0, %xmm0, %xmm0		# ymm0 = 4-lane accumulator, all zero
	movq	%rdi, %rax			# rax = n
	andq	$-4, %rax			# rax = vector bound = n & -4
	xorl	%ecx, %ecx			# rcx = i = 0 (shared index)

	# Vector loop: process 4 doubles per iteration while i < rax
	cmpq	%rax, %rcx
	jae	.Lreduce			# skip if fewer than 4 elements
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmovupd	(%rdx,%rcx,8), %ymm2		# load y[i..i+3]
	vmulpd	%ymm2, %ymm1, %ymm1		# lane products
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx			# i += 4
	cmpq	%rax, %rcx
	jb	.Lvec

	# Horizontal reduction: ymm0 -> scalar in xmm0 low double
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# fold high into low
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high double
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low = total of 4 lanes

	# Scalar tail: process remaining n mod 4 elements while i < n
	cmpq	%rdi, %rcx
	jae	.Ldone
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate into result
	addq	$1, %rcx			# i += 1
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
