	.section .rodata
	.align 8
.LC0:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Two half-steps per time step. */
	addq	%rdi, %rdi

	/* Bytes in one i-plane, and the end of the vectorized k range. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	salq	$3, %r15

	movq	%rsi, %r11
	subq	$2, %r11
	andq	$-4, %r11
	incq	%r11

	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	movq	$1, %r8

.Li_loop:
	movq	$1, %r9

.Lj_loop:
	/* Form the source and destination pointers for line (i,j,0). */
	movq	%r8, %rax
	imulq	%rsi, %rax
	addq	%r9, %rax
	imulq	%rsi, %rax
	leaq	(%rdx,%rax,8), %r10
	leaq	(%rcx,%rax,8), %r14
	movq	%r10, %rax

	/* Lines i-1, i+1, j-1, and j+1. */
	movq	%rax, %rbx
	subq	%r15, %rbx
	leaq	(%rax,%r15), %rbp

	movq	%rax, %r12
	movq	%rax, %r13
	movq	%rsi, %r10
	salq	$3, %r10
	subq	%r10, %r12
	addq	%r10, %r13

	movq	$1, %r10

.Lvector_test:
	cmpq	%r11, %r10
	jge	.Lscalar_part

	/* Centre and twice the centre. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* Second difference along i. */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rbx,%r10,8), %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2

	/* Second difference along j. */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r12,%r10,8), %ymm3, %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3

	/* Second difference along k. */
	vmovupd	8(%rax,%r10,8), %ymm4
	vsubpd	%ymm1, %ymm4, %ymm4
	vaddpd	-8(%rax,%r10,8), %ymm4, %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4

	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r10,8)

	addq	$4, %r10
	jmp	.Lvector_test

.Lscalar_part:
	/*
	 * At the test, increment k first.  Thus r10 is k+1 in the body,
	 * allowing the k < n-1 test without another register.
	 */
	incq	%r10
	cmpq	%rsi, %r10
	jge	.Lrow_done

	vmovsd	-8(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	vmovsd	-8(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%rbx,%r10,8), %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2

	vmovsd	-8(%r13,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	-8(%r12,%r10,8), %xmm3, %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3

	vmovsd	(%rax,%r10,8), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vaddsd	-16(%rax,%r10,8), %xmm4, %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4

	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, -8(%r14,%r10,8)

	jmp	.Lscalar_part

.Lrow_done:
	incq	%r9
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r9
	jl	.Lj_loop

	incq	%r8
	leaq	-1(%rsi), %rax
	cmpq	%rax, %r8
	jl	.Li_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
