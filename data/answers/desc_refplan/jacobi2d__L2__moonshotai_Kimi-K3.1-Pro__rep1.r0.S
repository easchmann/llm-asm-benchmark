	.section	.rodata
	.align 8
.LC0:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	.LC0(%rip), %ymm15
	addq	%rdi, %rdi

.Lhalf_step:
	movq	%rdx, %rbx
	leaq	(%rdx,%rsi,8), %r10
	leaq	(%r10,%rsi,8), %r12
	leaq	(%rcx,%rsi,8), %r11
	movl	$1, %r8d

.Lrow_loop:
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	incq	%rax
	movl	$1, %r9d

	cmpq	%rax, %r9
	jge	.Lscalar_setup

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

.Lscalar_setup:
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jge	.Lnext_row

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

.Lnext_row:
	leaq	(%rbx,%rsi,8), %rbx
	leaq	(%r10,%rsi,8), %r10
	leaq	(%r12,%rsi,8), %r12
	leaq	(%r11,%rsi,8), %r11

	incq	%r8
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8
	jl	.Lrow_loop

	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
