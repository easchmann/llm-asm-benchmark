	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	movq	%rdi, %rcx

	# Four independent vector accumulators.
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# Process sixteen doubles per iteration.
.Lloop16:
	cmpq	$16, %rcx
	jl	.Lremainder4

	vmovupd	0(%rsi), %ymm4
	vmovupd	32(%rsi), %ymm5
	vmovupd	64(%rsi), %ymm6
	vmovupd	96(%rsi), %ymm7

	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rsi
	subq	$16, %rcx
	jmp	.Lloop16

	# Process the remaining complete groups of four doubles.
.Lremainder4:
	cmpq	$4, %rcx
	jl	.Lreduce

.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jge	.Lloop4

.Lreduce:
	# Combine the four accumulators.
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0

	# Reduce four packed doubles to one scalar double.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle zero to three remaining elements.
	testq	%rcx, %rcx
	je	.Lsqrt

.Lscalar:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	$8, %rsi
	subq	$1, %rcx
	jne	.Lscalar

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
