	.section .rodata
	.p2align 3
.LC_0_125:
	.double	0.125

	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lreturn
	cmpq	$3, %rsi
	jl	.Lreturn

	/* rbp = tsteps, r12 = n, r15 = source, rbx = destination. */
	movq	%rdi, %rbp
	movq	%rsi, %r12
	movq	%rdx, %r15
	movq	%rcx, %rbx

	/* Row and plane strides in bytes. */
	leaq	(, %r12, 8), %r13
	movq	%r12, %r14
	imulq	%r12, %r14
	salq	$3, %r14

	vbroadcastsd	.LC_0_125(%rip), %ymm0

.Ltime_loop:
	movl	$2, %edi

.Lhalf_step:
	movq	$1, %rsi			/* i = 1 */

.Li_loop:
	movq	$1, %rdx			/* j = 1 */

.Lj_loop:
	/* q = (i*n + j)*n + 1. */
	movq	%rsi, %r10
	imulq	%r12, %r10
	addq	%rdx, %r10
	imulq	%r12, %r10
	incq	%r10

	/* Row pointers address the first interior element, k = 1. */
	leaq	(%r15, %r10, 8), %rcx
	leaq	(%rbx, %r10, 8), %rax

	/*
	 * m = n-2.
	 * r9  = V = 8 * (m rounded down to a multiple of four).
	 * r10 = E = 8*m.
	 */
	leaq	-2(%r12), %r9
	movq	%r9, %r10
	andq	$-4, %r9
	salq	$3, %r9
	salq	$3, %r10

	xorl	%r8d, %r8d			/* Byte offset from k = 1. */

.Lvector_test:
	cmpq	%r9, %r8
	jae	.Lscalar_test

	/* Center and k neighbors. */
	vmovupd	(%rcx, %r8), %ymm1
	vmovupd	-8(%rcx, %r8), %ymm3
	vmovupd	8(%rcx, %r8), %ymm5

	vaddpd	%ymm5, %ymm3, %ymm2
	vaddpd	%ymm1, %ymm1, %ymm4		/* 2*C */
	vsubpd	%ymm4, %ymm2, %ymm2

	/* j-1 and j+1 neighbors. */
	leaq	(%rcx, %r8), %r11
	subq	%r13, %r11
	vmovupd	(%r11), %ymm3
	addq	%r13, %r11
	addq	%r13, %r11
	vmovupd	(%r11), %ymm5

	vaddpd	%ymm5, %ymm3, %ymm3
	vsubpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* i-1 and i+1 neighbors. */
	leaq	(%rcx, %r8), %r11
	subq	%r14, %r11
	vmovupd	(%r11), %ymm3
	addq	%r14, %r11
	addq	%r14, %r11
	vmovupd	(%r11), %ymm5

	vaddpd	%ymm5, %ymm3, %ymm3
	vsubpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax, %r8)

	addq	$32, %r8
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%r10, %r8
	jae	.Lrow_done

	/* Scalar center and k neighbors. */
	vmovsd	(%rcx, %r8), %xmm1
	vmovsd	-8(%rcx, %r8), %xmm3
	vmovsd	8(%rcx, %r8), %xmm5

	vaddsd	%xmm5, %xmm3, %xmm2
	vaddsd	%xmm1, %xmm1, %xmm4		/* 2*C */
	vsubsd	%xmm4, %xmm2, %xmm2

	/* Scalar j neighbors. */
	leaq	(%rcx, %r8), %r11
	subq	%r13, %r11
	vmovsd	(%r11), %xmm3
	addq	%r13, %r11
	addq	%r13, %r11
	vmovsd	(%r11), %xmm5

	vaddsd	%xmm5, %xmm3, %xmm3
	vsubsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	/* Scalar i neighbors. */
	leaq	(%rcx, %r8), %r11
	subq	%r14, %r11
	vmovsd	(%r11), %xmm3
	addq	%r14, %r11
	addq	%r14, %r11
	vmovsd	(%r11), %xmm5

	vaddsd	%xmm5, %xmm3, %xmm3
	vsubsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax, %r8)

	addq	$8, %r8
	jmp	.Lscalar_test

.Lrow_done:
	incq	%rdx
	leaq	-1(%r12), %r11
	cmpq	%r11, %rdx
	jl	.Lj_loop

	incq	%rsi
	leaq	-1(%r12), %r11
	cmpq	%r11, %rsi
	jl	.Li_loop

	/* Swap source and destination after each complete sweep. */
	movq	%r15, %r11
	movq	%rbx, %r15
	movq	%r11, %rbx

	decl	%edi
	jnz	.Lhalf_step

	decq	%rbp
	jnz	.Ltime_loop

.Lreturn:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
