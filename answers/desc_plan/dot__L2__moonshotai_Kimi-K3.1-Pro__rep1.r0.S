	.text
	.globl	dot
	.type	dot, @function
	.p2align 4
dot:
	# n4 = n rounded down to a multiple of four.
	movq	%rdi, %rax
	andq	$-4, %rax

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ecx, %ecx

	cmpq	%rax, %rcx
	jae	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmovupd	(%rdx,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector_loop

.Lreduce:
	# Sum the four accumulator lanes into the low double of XMM0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# RCX now equals n4; process the remaining zero to three elements.
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
