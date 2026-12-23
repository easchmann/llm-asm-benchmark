	.text
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y ; result in xmm0
	# rcx = i ; rax = n & -4 (number of elements handled by the vector loop)

	vxorpd	%ymm0, %ymm0, %ymm0		# 4-lane accumulator
	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3
	xorl	%ecx, %ecx			# i = 0

	testq	%rax, %rax
	jz	.Lreduce			# n < 4: no vector part

	.p2align 4
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3]   (unaligned)
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0		# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

.Lreduce:
	# reduce ymm0's 4 lanes into the low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper two lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vunpckhpd %xmm0, %xmm0, %xmm1		# xmm1 = [a1+a3, a1+a3]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 = total sum

.Lscalar:
	cmpq	%rdi, %rcx			# i >= n ?
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0		# accumulate
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper				# keeps xmm0 intact
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
