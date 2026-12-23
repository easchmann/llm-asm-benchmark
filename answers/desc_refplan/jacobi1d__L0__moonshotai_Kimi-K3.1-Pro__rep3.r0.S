	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	# Each time step consists of two half-steps: A -> B, then B -> A.
	addq	%rdi, %rdi

	# r8 = 1 + ((n - 2) & -4): end of the four-element vector part.
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8

	# r9 = n - 1: end of the interior.
	leaq	-1(%rsi), %r9

	vbroadcastsd	.LCthree(%rip), %ymm2

.Lhalf_step:
	movq	$1, %rax

.Lvector_loop:
	cmpq	%r8, %rax
	jge	.Lscalar_loop

	vmovupd	-8(%rdx,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	jmp	.Lvector_loop

.Lscalar_loop:
	cmpq	%r9, %rax
	jge	.Lhalf_step_done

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
	jnz	.Lhalf_step

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
.LCthree:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
