	.text
	.p2align	4
	.globl	dot
	.type	dot, @function
dot:
	# rdi = n, rsi = x, rdx = y
	# Four independent accumulators for the 16-element main loop.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax              # element index
	movq	%rdi, %r8
	andq	$-16, %r8               # end of 16-element blocks
	testq	%r8, %r8
	je	.Lvector4_setup

	.p2align	4
.Lloop16:
	vmovupd	0(%rsi,%rax,8), %ymm4
	vmulpd	0(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%r8, %rax
	jb	.Lloop16

.Lvector4_setup:
	movq	%rdi, %r8
	andq	$-4, %r8                # end of 4-element blocks
	cmpq	%r8, %rax
	jae	.Lreduce

	.p2align	4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lloop4

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	# Horizontal sum of the four vector lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# At most three scalar elements remain.
.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
