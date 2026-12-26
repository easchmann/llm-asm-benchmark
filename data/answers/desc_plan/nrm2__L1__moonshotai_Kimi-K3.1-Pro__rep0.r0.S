	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	movq	%rsi, %rax
	movq	%rdi, %rcx
	vxorpd	%ymm0, %ymm0, %ymm0

	cmpq	$4, %rcx
	jb	.Lreduce

	.p2align	4
.Lvector_loop:
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rcx, %rcx
	jz	.Lsquare_root

.Lscalar_tail:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rax
	decq	%rcx
	jnz	.Lscalar_tail

.Lsquare_root:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
