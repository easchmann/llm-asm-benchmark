	.section	.rodata
	.p2align	3
.LC3:
	.double	3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# Each time step consists of two half-steps.
	addq	%rdi, %rdi

	# r8 = 1 + ((n - 2) & -4): end of the four-element vector part.
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	addq	$1, %r8

	# r9 = n - 1: one past the last interior element.
	leaq	-1(%rsi), %r9

	vbroadcastsd	.LC3(%rip), %ymm2

.Lhalf_step:
	movl	$1, %eax
	cmpq	%r8, %rax
	jae	.Lscalar_loop

.Lvector_loop:
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	8(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lvector_loop

.Lscalar_loop:
	cmpq	%r9, %rax
	jae	.Lhalf_step_done

	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscalar_loop

.Lhalf_step_done:
	xchgq	%rdx, %rcx
	decq	%rdi
	jne	.Lhalf_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
