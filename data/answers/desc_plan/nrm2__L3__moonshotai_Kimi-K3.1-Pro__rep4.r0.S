	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x
	# rax = current element index, rcx = n rounded down to a multiple of 4
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-4, %rcx
	vxorpd	%ymm0, %ymm0, %ymm0

	# Accumulate four elements per iteration.
	cmpq	%rcx, %rax
	jae	.Lreduce
.Lvector_loop:
	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvector_loop

.Lreduce:
	# Add the upper two lanes to the lower two lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the remaining high lane to the low lane.
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Process the remaining zero to three elements.
.Ltail_test:
	cmpq	%rdi, %rax
	jae	.Lsqrt
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltail_test

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
