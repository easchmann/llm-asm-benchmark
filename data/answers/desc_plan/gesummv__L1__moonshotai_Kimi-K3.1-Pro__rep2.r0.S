	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	# RCX = row size in bytes, RAX = vectorized row size in bytes.
	leaq	0(,%rdi,8), %rcx
	movq	%rdi, %rax
	andq	$-4, %rax
	leaq	0(,%rax,8), %rax

	# R10 counts rows; RSI, RDX, and R9 advance through A, B, and y.
	movq	%rdi, %r10

	.p2align	4
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%r11d, %r11d

	testq	%rax, %rax
	je	.Lreduce

	.p2align	4
.Lvector_loop:
	vmovupd	(%r8,%r11), %ymm4

	vmovupd	(%rsi,%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$32, %r11
	cmpq	%rax, %r11
	jb	.Lvector_loop

.Lreduce:
	# Reduce the A accumulator to one scalar double in XMM2.
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Reduce the B accumulator to one scalar double in XMM3.
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	cmpq	%rcx, %r11
	jae	.Lcombine

	.p2align	4
.Lscalar_loop:
	vmovsd	(%r8,%r11), %xmm4

	vmovsd	(%rsi,%r11), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r11), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	addq	$8, %r11
	cmpq	%rcx, %r11
	jb	.Lscalar_loop

.Lcombine:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%rcx, %rsi
	addq	%rcx, %rdx
	addq	$8, %r9
	decq	%r10
	jnz	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
