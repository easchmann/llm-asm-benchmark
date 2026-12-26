	.section	.rodata
	.p2align	3
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	/* Each time step consists of two half-steps. */
	addq	%rdi, %rdi
	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	/* Source rows 0, 1, and 2, and destination row 1. */
	movq	%rdx, %rbx
	leaq	(%rdx,%rsi,8), %r10
	leaq	(%r10,%rsi,8), %r12
	leaq	(%rcx,%rsi,8), %r11

	movq	$1, %r8

.Lrow_loop:
	/* Vector endpoint: 1 + ((n - 2) & -4). */
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	incq	%rax
	movq	$1, %r9

	cmpq	%rax, %r9
	jge	.Lscalar_start

.Lvector_loop:
	vmovupd	(%r10,%r9,8), %ymm0
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector_loop

.Lscalar_start:
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jge	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	cmpq	%rax, %r9
	jl	.Lscalar_loop

.Lrow_done:
	leaq	(%r10,%rsi,8), %r10
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11

	incq	%r8
	cmpq	%rax, %r8
	jl	.Lrow_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
