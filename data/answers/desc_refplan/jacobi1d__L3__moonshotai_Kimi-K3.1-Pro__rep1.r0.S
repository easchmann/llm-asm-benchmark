	.section .rodata
	.p2align 3
.LC3:
	.double 3.0

	.text
	.p2align 4
	.globl jacobi1d
	.type jacobi1d, @function
jacobi1d:
	# rdi = 2 * tsteps half-steps.  During each half-step, rdx is the
	# source and rcx is the destination; the pointers are swapped afterward.
	addq	%rdi, %rdi

	# Vector end: 1 + ((n - 2) & -4).  Scalar end: n - 1.
	leaq	-2(%rsi), %r8
	andq	$-4, %r8
	incq	%r8
	leaq	-1(%rsi), %r9

	vbroadcastsd	.LC3(%rip), %ymm2

.Lhalf_step:
	movl	$1, %eax

	cmpq	%r8, %rax
	jge	.Lscalar_entry

.Lvector_loop:
	# dst[i..i+3] = (src[i-1..i+2] + src[i..i+3]
	#                + src[i+1..i+4]) / 3
	vmovupd	-8(%rdx,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vaddpd	8(%rdx,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.Lvector_loop

.Lscalar_entry:
	cmpq	%r9, %rax
	jge	.Lhalf_step_done

.Lscalar_loop:
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)

	incq	%rax
	cmpq	%r9, %rax
	jl	.Lscalar_loop

.Lhalf_step_done:
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	ret
	.size jacobi1d, .-jacobi1d

	.section .note.GNU-stack,"",@progbits
