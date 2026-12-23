	.text
	.globl dot
	.type dot, @function
dot:
	# rdi = n, rsi = x, rdx = y, result in xmm0
	vxorpd		%ymm0, %ymm0, %ymm0		# vector accumulator = 0

	movq		%rdi, %rax
	andq		$-4, %rax			# rax = n & -4 (vectorized count)
	xorl		%ecx, %ecx			# i = 0
	testq		%rax, %rax
	je		.Lreduce

	.p2align 4
.Lvec:
	vmovupd		(%rsi,%rcx,8), %ymm1		# x[i..i+3]
	vmulpd		(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd		%ymm1, %ymm0, %ymm0		# acc += ...
	addq		$4, %rcx
	cmpq		%rcx, %rax
	jg		.Lvec

.Lreduce:
	# sum the 4 lanes of ymm0 into the low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = lanes 2,3
	vaddpd		%xmm1, %xmm0, %xmm0		# xmm0 = [l0+l2, l1+l3]
	vpermilpd	$1, %xmm0, %xmm1		# xmm1 = swap halves
	vaddsd		%xmm1, %xmm0, %xmm0		# xmm0 = total so far

.Lscalar:
	cmpq		%rcx, %rdi
	jle		.Ldone
	vmovsd		(%rsi,%rcx,8), %xmm1
	vmulsd		(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	incq		%rcx
	jmp		.Lscalar

.Ldone:
	vzeroupper				# keeps the result in xmm0
	ret
	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
