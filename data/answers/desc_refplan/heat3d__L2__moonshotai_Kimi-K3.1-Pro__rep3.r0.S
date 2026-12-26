	.section .rodata
	.p2align 3
.LC_0_125:
	.double 0.125

	.text
	.p2align 4
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Two half-steps per time step, initially A -> B. */
	salq	$1, %rdi

	/* r15 = 8*n*n, the byte distance between adjacent i-planes. */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	salq	$3, %r15

	vbroadcastsd	.LC_0_125(%rip), %ymm15

.Lhalf_step:
	movq	$1, %r8			/* i = 1 */

.Li_loop:
	movq	$1, %r9			/* j = 1 */

.Lj_loop:
	/*
	 * Form the source and destination pointers for line (i,j,0).
	 * rax initially holds the byte offset (i*n+j)*n*8.
	 */
	movq	%r8, %rax
	imulq	%rsi, %rax
	addq	%r9, %rax
	imulq	%rsi, %rax
	salq	$3, %rax

	leaq	(%rcx,%rax), %r14	/* destination line */
	addq	%rdx, %rax		/* source line */

	movq	%rax, %rbx
	subq	%r15, %rbx		/* line (i-1,j,0) */
	movq	%rax, %rbp
	addq	%r15, %rbp		/* line (i+1,j,0) */

	leaq	0(,%rsi,8), %r10	/* 8*n, adjacent j-line distance */
	movq	%rax, %r12
	subq	%r10, %r12		/* line (i,j-1,0) */
	movq	%rax, %r13
	addq	%r10, %r13		/* line (i,j+1,0) */

	/* Vector part ends at k = 1 + ((n-2) & -4). */
	movq	%rsi, %r11
	subq	$2, %r11
	andq	$-4, %r11
	addq	$1, %r11

	movq	$1, %r10		/* k = 1 */

.Lvector_test:
	cmpq	%r11, %r10
	jge	.Lscalar_prepare

	/* ymm0 = centre, ymm1 = twice the centre. */
	vmovupd	(%rax,%r10,8), %ymm0
	vaddpd	%ymm0, %ymm0, %ymm1

	/* D_i, in the order (A[i+1] - 2*centre) + A[i-1]. */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rbx,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	/* D_j. */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%r12,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	/* D_k. */
	vmovupd	8(%rax,%r10,8), %ymm4
	vsubpd	%ymm1, %ymm4, %ymm4
	vmovupd	-8(%rax,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4

	/* centre + 0.125 * ((D_i + D_j) + D_k). */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r10,8)

	addq	$4, %r10
	jmp	.Lvector_test

.Lscalar_prepare:
	/* The scalar loop runs while k < n-1. */
	leaq	-1(%rsi), %r11

.Lscalar_test:
	cmpq	%r11, %r10
	jge	.Lline_done

	vmovsd	(%rax,%r10,8), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1

	/* D_i. */
	vmovsd	(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rbx,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2

	/* D_j. */
	vmovsd	(%r13,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%r12,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm3, %xmm3

	/* D_k. */
	vmovsd	8(%rax,%r10,8), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	-8(%rax,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4

	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r10,8)

	incq	%r10
	jmp	.Lscalar_test

.Lline_done:
	/* Advance j; interior j values are 1 through n-2. */
	incq	%r9
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r9
	jl	.Lj_loop

	/* Advance i; interior i values are 1 through n-2. */
	incq	%r8
	leaq	-1(%rsi), %r10
	cmpq	%r10, %r8
	jl	.Li_loop

	/* Exchange source and destination for the next half-step. */
	xchgq	%rdx, %rcx
	decq	%rdi
	jnz	.Lhalf_step

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret

	.size	heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
