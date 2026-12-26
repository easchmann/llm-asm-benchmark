	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %rbx
	leaq	(,%rdi,8), %r12
	movq	%rdi, %r13
	andq	$-4, %r13

.Lrow_loop:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%r10d, %r10d

	cmpq	%r13, %r10
	jge	.Lreduce

.Lvector_loop:
	vmovupd	(%r8,%r10,8), %ymm4

	vmovupd	(%rsi,%r10,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	(%rdx,%r10,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$4, %r10
	cmpq	%r13, %r10
	jl	.Lvector_loop

.Lreduce:
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vpermilpd	$1, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	cmpq	%rdi, %r10
	jge	.Lfinish_row

.Lscalar_loop:
	vmovsd	(%r8,%r10,8), %xmm4

	vmovsd	(%rsi,%r10,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	vmovsd	(%rdx,%r10,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3

	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lscalar_loop

.Lfinish_row:
	vmovsd	%xmm2, (%rcx)

	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

	addq	%r12, %rsi
	addq	%r12, %rdx
	addq	$8, %rcx
	addq	$8, %r9

	decq	%rbx
	jnz	.Lrow_loop

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
