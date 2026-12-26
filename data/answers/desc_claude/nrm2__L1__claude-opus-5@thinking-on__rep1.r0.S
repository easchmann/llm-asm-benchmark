	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdi = n, rsi = x  -> returns sqrt(sum x[i]^2) in xmm0
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3

	movq	%rdi, %rax		# rax = remaining count
	cmpq	$16, %rax
	jl	.Ltail4

	.p2align 4
.Lloop16:
	vmovupd	(%rsi), %ymm4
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
	subq	$16, %rax
	cmpq	$16, %rax
	jge	.Lloop16

.Ltail4:
	cmpq	$4, %rax
	jl	.Lcombine

	.p2align 4
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jge	.Lloop4

.Lcombine:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rax, %rax
	jle	.Ldone

	.p2align 4
.Lscalar:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	decq	%rax
	jnz	.Lscalar

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
