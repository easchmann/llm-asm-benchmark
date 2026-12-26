	.text
	.globl	dot
	.type	dot, @function
dot:
	# System V: n in rdi, x in rsi, y in rdx, result in xmm0
	vpxor	%ymm0, %ymm0, %ymm0		# 4-lane accumulator = 0.0

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3  (vector limit)
	xorl	%ecx, %ecx			# i = 0

	cmpq	%rax, %rcx
	jae	.Lreduce			# n < 4: skip vector loop

	.p2align 4
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3]  (unaligned ok)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

.Lreduce:
	# fold the 4 lanes of ymm0 into a single scalar in the low lane of xmm0
	vextractf128 $1, %ymm0, %xmm1		# xmm1 = top 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# [a+c, b+d]
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 = high double = b+d
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = sum of 4 lanes

	cmpq	%rdi, %rcx
	jae	.Ldone				# no scalar leftovers

	.p2align 4
.Lscalar:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar

.Ldone:
	vzeroupper				# clears ymm0 upper bits, keeps xmm0
	ret
	.size	dot, .-dot

	.section .note.GNU-stack,"",@progbits
