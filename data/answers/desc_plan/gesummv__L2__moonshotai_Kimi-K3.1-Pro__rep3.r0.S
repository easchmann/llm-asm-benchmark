	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# RAX = row size in bytes (8*n), RCX = vectorized byte extent.
	leaq	(,%rdi,8), %rax
	movq	%rax, %rcx
	andq	$-32, %rcx

	# R10 = rows remaining. RCX no longer holds tmp, which is unused.
	movq	%rdi, %r10

.Lrow_loop:
	xorl	%r11d, %r11d
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

.Lvector_loop:
	cmpq	%rcx, %r11
	jae	.Lreduce

	vmovupd	(%r8,%r11), %ymm4

	vmovupd	(%rsi,%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$32, %r11
	jmp	.Lvector_loop

.Lreduce:
	# Reduce the four partial sums for A*x.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the four partial sums for B*x.
	vextractf128	$1, %ymm3, %xmm5
	vaddpd	%xmm5, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

.Lscalar_tail:
	cmpq	%rax, %r11
	jae	.Lcombine

	vmovsd	(%r8,%r11), %xmm4

	vmovsd	(%rsi,%r11), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r11), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	addq	$8, %r11
	jmp	.Lscalar_tail

.Lcombine:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%rax, %rsi
	addq	%rax, %rdx
	addq	$8, %r9
	decq	%r10
	jnz	.Lrow_loop

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
