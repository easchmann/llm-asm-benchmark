	.section .rodata
	.p2align 3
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

	/* rdi = number of half-steps, initially A -> B. */
	leaq	(%rdi,%rdi), %rdi

	/* r15 = 8*n*n, the byte distance between adjacent i-planes. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	/* Vector k values are 1, 5, ... while k < r11. */
	leaq	-2(%rsi), %r11
	andq	$-4, %r11
	incq	%r11

	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf_step:
	movq	$1, %r8

.Li_loop:
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r8
	jge	.Lhalf_step_done

	movq	$1, %r9

.Lj_loop:
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r9
	jge	.Lj_loop_done

	/* Form 8*((i*n+j)*n), then the source and destination lines. */
	movq	%r8, %r14
	imulq	%rsi, %r14
	addq	%r9, %r14
	imulq	%rsi, %r14
	leaq	(%rdx,%r14,8), %rax
	leaq	(%rcx,%r14,8), %r14

	/* Lines for i-1, i+1, j-1, and j+1. */
	movq	%rax, %rbx
	subq	%r15, %rbx
	movq	%rax, %rbp
	addq	%r15, %rbp

	movq	%rsi, %r10
	shlq	$3, %r10
	movq	%rax, %r12
	subq	%r10, %r12
	movq	%rax, %r13
	addq	%r10, %r13

	movq	$1, %r10

.Lk_vector:
	cmpq	%r11, %r10
	jge	.Lk_scalar_setup

	/* ymm0 = centre, ymm1 = centre + centre. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* Second difference along i. */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%rbx,%r10,8), %ymm2, %ymm2

	/* Second difference along j. */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r12,%r10,8), %ymm3, %ymm3

	/* Second difference along k. */
	vmovupd	8(%rax,%r10,8), %ymm4
	vsubpd	%ymm1, %ymm4, %ymm4
	vaddpd	-8(%rax,%r10,8), %ymm4, %ymm4

	/* centre + 0.125*d_i + 0.125*d_j + 0.125*d_k. */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	%ymm0, (%r14,%r10,8)
	addq	$4, %r10
	jmp	.Lk_vector

.Lk_scalar_setup:
	/*
	 * In the scalar loop r10 = k+1.  Thus r10 < n is exactly
	 * k < n-1, and the current element has displacement -8.
	 */
	incq	%r10

.Lk_scalar:
	cmpq	%rsi, %r10
	jge	.Lrow_done

	vmovsd	-8(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	/* Second difference along i. */
	vmovsd	-8(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	-8(%rbx,%r10,8), %xmm2, %xmm2

	/* Second difference along j. */
	vmovsd	-8(%r13,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	-8(%r12,%r10,8), %xmm3, %xmm3

	/* Second difference along k: neighbours k+1 and k-1. */
	vmovsd	(%rax,%r10,8), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vaddsd	-16(%rax,%r10,8), %xmm4, %xmm4

	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	vmovsd	%xmm0, -8(%r14,%r10,8)
	incq	%r10
	jmp	.Lk_scalar

.Lrow_done:
	incq	%r9
	jmp	.Lj_loop

.Lj_loop_done:
	incq	%r8
	jmp	.Li_loop

.Lhalf_step_done:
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
