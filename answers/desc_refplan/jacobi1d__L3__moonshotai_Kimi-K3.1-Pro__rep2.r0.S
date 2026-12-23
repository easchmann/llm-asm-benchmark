	.section	.rodata
	.align 8
.LC3:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# Two half-steps per time step.  rdx is the source and rcx the
	# destination; these pointers are exchanged after every half-step.
	leaq	(%rdi,%rdi), %rdi

	# r8 = 1 + ((n - 2) & -4): first index after the vectorizable part.
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8

	# r9 = n - 1: exclusive end of the interior indices.
	leaq	-1(%rsi), %r9

	vbroadcastsd	.LC3(%rip), %ymm2

.Lhalf_step:
	movq	$1, %rax

.Lvector_loop:
	cmpq	%r8, %rax
	jge	.Lscalar_loop

	vmovupd	-8(%rdx,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lnext_half_step

	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lnext_half_step:
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
