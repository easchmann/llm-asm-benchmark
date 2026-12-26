	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# Accumulate four independent partial sums.
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rdi, %rax

	cmpq	$4, %rax
	jb	.Lreduce

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lvector_loop

.Lreduce:
	# Add the upper two lanes to the lower two lanes.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the two remaining lanes, leaving the sum in xmm0[0].
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Process the zero to three remaining elements.
	testq	%rax, %rax
	jz	.Lsqrt

.Ltail_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%rax
	jnz	.Ltail_loop

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
