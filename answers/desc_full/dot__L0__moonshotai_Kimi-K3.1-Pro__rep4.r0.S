	.text
	.globl	dot
	.type	dot, @function
	.p2align	4
dot:
	/* Four vector accumulators; %rax is the element index. */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorl	%eax, %eax

	/* Process 16 elements per iteration. */
	movq	%rdi, %rcx
	andq	$-16, %rcx
	je	.Lvector_tail

	.p2align	4
.Lloop_16:
	vmovupd	  (%rsi,%rax,8), %ymm4
	vmovupd	32(%rsi,%rax,8), %ymm5
	vmovupd	64(%rsi,%rax,8), %ymm6
	vmovupd	96(%rsi,%rax,8), %ymm7

	vmulpd	  (%rdx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop_16

.Lvector_tail:
	/* Process complete groups of four elements. */
	movq	%rdi, %rcx
	andq	$-4, %rcx
	cmpq	%rcx, %rax
	jae	.Lreduce

	.p2align	4
.Lloop_4:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop_4

.Lreduce:
	/* Combine the accumulators, then reduce four lanes to a scalar. */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Handle the remaining zero to three elements. */
.Lscalar_tail:
	cmpq	%rdi, %rax
	jae	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	(%rdx,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar_tail

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
