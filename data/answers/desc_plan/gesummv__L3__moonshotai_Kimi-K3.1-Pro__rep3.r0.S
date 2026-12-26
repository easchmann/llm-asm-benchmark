	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# RDI = n, RSI = A row, RDX = B row, R8 = x, R9 = y
	# XMM0 = alpha, XMM1 = beta
	movq	%rdi, %rcx
	andq	$-4, %rcx		# RCX = n rounded down to a multiple of 4

	movq	%rdi, %rax
	shlq	$3, %rax		# RAX = row stride in bytes (8*n)
	movq	%rdi, %r10		# R10 = rows remaining

.Lrow_loop:
	xorl	%r11d, %r11d		# R11 = j
	vxorpd	%ymm2, %ymm2, %ymm2	# A dot-product accumulators
	vxorpd	%ymm3, %ymm3, %ymm3	# B dot-product accumulators

	cmpq	%rcx, %r11
	jae	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%r11,8), %ymm4
	vmovupd	(%rsi,%r11,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %r11
	cmpq	%rcx, %r11
	jb	.Lvector_loop

.Lreduce:
	# Reduce YMM2 to dotA in the low lane of XMM2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce YMM3 to dotB in the low lane of XMM3.
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	# Handle the remaining zero to three elements.
	cmpq	%rdi, %r11
	jae	.Lcombine

.Lscalar_tail:
	vmovsd	(%r8,%r11,8), %xmm4

	vmovsd	(%rsi,%r11,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r11,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	addq	$1, %r11
	cmpq	%rdi, %r11
	jb	.Lscalar_tail

.Lcombine:
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * dotA
	vmulsd	%xmm1, %xmm3, %xmm3	# beta * dotB
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%rax, %rsi		# Next A row
	addq	%rax, %rdx		# Next B row
	addq	$8, %r9			# Next y element
	decq	%r10
	jne	.Lrow_loop

	vzeroupper
	ret

	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
