	.text
	.globl	dot
	.type	dot, @function
dot:
	# System V: rdi = n, rsi = x, rdx = y; result returned in xmm0.
	vxorpd	%ymm0, %ymm0, %ymm0		# 4 accumulator lanes = 0.0

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & ~3  (full 4-element blocks)

	xorl	%ecx, %ecx			# i = 0

.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1		# x[i..i+3], unaligned
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_done:
	# Horizontal reduction of the 4 lanes into the low lane of xmm0.
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = upper 2 lanes
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a0+a2, a1+a3]
	vhaddpd	%xmm0, %xmm0, %xmm0		# xmm0[0] = total sum

	# Scalar tail: i currently equals n & ~3, add remaining n & 3 products.
.Lsc_loop:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1		# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	jmp	.Lsc_loop

.Ldone:
	vzeroupper				# clears upper halves only; xmm0 intact
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
