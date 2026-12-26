	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# Accumulate four independent partial sums, four doubles per iteration.
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %rcx
	shrq	$2, %rcx
	jz	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lvector_loop

.Lreduce:
	# Reduce the four vector lanes to the low double of xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle the remaining zero to three elements.
	andq	$3, %rdi
	jz	.Lsqrt

	.p2align 4
.Ltail_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%rdi
	jnz	.Ltail_loop

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
