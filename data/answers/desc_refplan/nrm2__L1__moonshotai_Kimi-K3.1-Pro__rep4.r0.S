	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# ymm0 holds four partial sums; rcx is the element index.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ecx, %ecx

	# Process groups of four elements, without reading past the end.
	movq	%rdi, %rax
	andq	$-4, %rax

.Lvector_test:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvector_test

.Lreduce:
	# Add lanes 2 and 3 to lanes 0 and 1, respectively.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the remaining high double to the low double.
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lscalar_test:
	cmpq	%rdi, %rcx
	jge	.Lsqrt
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_test

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
