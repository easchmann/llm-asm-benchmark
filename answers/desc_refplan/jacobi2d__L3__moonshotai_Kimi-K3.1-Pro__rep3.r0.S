	.section .rodata
	.p2align 3
.Ljacobi2d_constant:
	.double	0.2

	.text
	.p2align 4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/* Each time step consists of two half-steps: A -> B, then B -> A. */
	addq	%rdi, %rdi

	/* Vector columns end at 1 + ((n - 2) & -4). */
	leaq	-2(%rsi), %rax
	andq	$-4, %rax
	incq	%rax

	/* Exclusive scalar column bound: n - 1. */
	leaq	-1(%rsi), %r13

	vbroadcastsd	.Ljacobi2d_constant(%rip), %ymm15

.Lhalf_step:
	/* Initialize pointers for source/destination row 1. */
	leaq	(,%rsi,8), %r9		/* r9 = row stride in bytes */
	movq	%rdx, %rbx		/* source row i-1 */
	leaq	(%rdx,%r9), %r10	/* source row i */
	leaq	(%r10,%r9), %r12	/* source row i+1 */
	leaq	(%rcx,%r9), %r11	/* destination row i */

	/* There are n-2 interior rows. */
	leaq	-2(%rsi), %r8

.Lrow_loop:
	movq	$1, %r9
	cmpq	%rax, %r9
	jge	.Lscalar_test

.Lvector_loop:
	vmovupd	(%r10,%r9,8), %ymm0
	vaddpd	-8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	8(%r10,%r9,8), %ymm0, %ymm0
	vaddpd	(%rbx,%r9,8), %ymm0, %ymm0
	vaddpd	(%r12,%r9,8), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%r9,8)

	addq	$4, %r9
	cmpq	%rax, %r9
	jl	.Lvector_loop

.Lscalar_test:
	cmpq	%r13, %r9
	jge	.Lrow_done

.Lscalar_loop:
	vmovsd	(%r10,%r9,8), %xmm0
	vaddsd	-8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	8(%r10,%r9,8), %xmm0, %xmm0
	vaddsd	(%rbx,%r9,8), %xmm0, %xmm0
	vaddsd	(%r12,%r9,8), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r9,8)

	incq	%r9
	cmpq	%r13, %r9
	jl	.Lscalar_loop

.Lrow_done:
	leaq	(,%rsi,8), %r9
	addq	%r9, %rbx
	addq	%r9, %r10
	addq	%r9, %r12
	addq	%r9, %r11

	decq	%r8
	jnz	.Lrow_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	jacobi2d, .-jacobi2d
	.section .note.GNU-stack,"",@progbits
