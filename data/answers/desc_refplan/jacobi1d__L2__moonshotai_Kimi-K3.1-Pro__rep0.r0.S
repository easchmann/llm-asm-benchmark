	.section .rodata
	.align 8
.LC3:
	.double 3.0

	.text
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	addq	%rdi, %rdi		# 2 * tsteps half-steps

	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8			# r8 = 1 + ((n - 2) & -4)
	leaq	-1(%rsi), %r9		# end of interior: n - 1

	vbroadcastsd	.LC3(%rip), %ymm2

.Lhalf_step:
	movq	$1, %rax
	cmpq	%r8, %rax
	jge	.Lscalar

	.p2align 4
.Lvector:
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvector

.Lscalar:
	cmpq	%r9, %rax
	jge	.Lswap

	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lscalar

.Lswap:
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	ret
	.size jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
