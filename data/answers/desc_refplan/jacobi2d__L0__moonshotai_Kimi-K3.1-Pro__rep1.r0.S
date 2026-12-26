	.section .rodata
	.p2align 3
.LC_point_two:
	.double	0.2

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	.LC_point_two(%rip), %ymm15

	/* Each time step consists of two half-steps. */
	leaq	(%rdi,%rdi), %rdi

	/* Keep n-1 in rsi; it is the exclusive row/column bound. */
	decq	%rsi

.Lhalf_step:
	/* Byte stride 8*n = 8 + 8*(n-1). */
	leaq	8(,%rsi,8), %rax

	/* Source rows 0, 1, and 2, and destination row 1. */
	movq	%rdx, %rbx
	leaq	(%rdx,%rax), %r10
	leaq	(%r10,%rax), %r12
	leaq	(%rcx,%rax), %r11

	movq	$1, %r8

	/* Vector columns end at 1 + ((n-2) & -4). */
	leaq	-1(%rsi), %rax
	andq	$-4, %rax
	incq	%rax

.Lrow_test:
	cmpq	%rsi, %r8
	jge	.Lhalf_step_done

	movq	$1, %r9
	cmpq	%rax, %r9
	jge	.Lscalar_test

.Lvector_loop:
	/* Centre. */
	vmovupd	(%r10,%r9,8), %ymm0

	/* Left. */
	vmovupd	-8(%r10,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	/* Right. */
	vmovupd	8(%r10,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	/* Row i+1. */
	vmovupd	(%r12,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	/* Row i-1. */
	vmovupd	(%rbx,%r9,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%rsi, %r9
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
	cmpq	%rsi, %r9
	jl	.Lscalar_loop

.Lrow_done:
	/* Advance all four row pointers by 8*n bytes. */
	leaq	8(,%rsi,8), %r9
	addq	%r9, %r10
	addq	%r9, %rbx
	addq	%r9, %r12
	addq	%r9, %r11

	incq	%r8
	jmp	.Lrow_test

.Lhalf_step_done:
	/* The other matrix becomes the source for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jne	.Lhalf_step

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section .note.GNU-stack,"",@progbits
