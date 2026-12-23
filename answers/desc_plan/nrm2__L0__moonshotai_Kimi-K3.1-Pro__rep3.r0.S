	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	xorq	%rax, %rax
	movq	%rdi, %rcx
	andq	$-4, %rcx
	vxorpd	%ymm0, %ymm0, %ymm0

.Lvector_loop:
	cmpq	%rcx, %rax
	jge	.Lreduce
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_tail:
	cmpq	%rdi, %rax
	jge	.Lfinish
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar_tail

.Lfinish:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
