	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rdx = n rounded down to a multiple of four
	movq	%rdi, %rdx
	andq	$-4, %rdx

	# rcx = scalar tail count (0 through 3)
	movq	%rdi, %rcx
	subq	%rdx, %rcx

	# rax = current pointer, r8 = end of the vectorized portion
	movq	%rsi, %rax
	leaq	(%rsi,%rdx,8), %r8

	vxorpd	%ymm0, %ymm0, %ymm0
	testq	%rdx, %rdx
	je	.Lreduce

.Lvector_loop:
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	cmpq	%r8, %rax
	jne	.Lvector_loop

.Lreduce:
	# Add the upper two accumulator lanes to the lower two.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0

	# Add the remaining high lane to the low lane.
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rcx, %rcx
	je	.Lfinish

.Lscalar_loop:
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	decq	%rcx
	jne	.Lscalar_loop

.Lfinish:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
