	.text
	.globl axpy
axpy:
	/* System V AMD64: rdi = n, xmm0 = a, rsi = x, rdx = y */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	subq	$8, %rsp

	movq	%rdi, %r10      /* n */
	movq	%rsi, %r11      /* x */
	movq	%rdx, %r12      /* y */

	cmpq	$4, %r10
	jl	.scalar_only

	/* Vector path with AVX2 */
	vbroadcastsd	%xmm0, %ymm0	/* a in all 4 lanes */

	movq	%r10, %r13
	shrq	$2, %r13		/* number of full vectors */
	xorq	%r14, %r14

.Lvector_loop:
	vmovupd	(%r11,%r14,8), %ymm1	/* x[i..i+3] */
	vmovupd	(%r12,%r14,8), %ymm2	/* y[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* a*x */
	vaddpd	%ymm1, %ymm2, %ymm2		/* a*x + y */
	vmovupd	%ymm2, (%r12,%r14,8)
	addq	$4, %r14
	decq	%r13
	jnz	.Lvector_loop

	/* Handle remainder: remaining = n - (r14) */
	movq	%r10, %rdx
	subq	%r14, %rdx			/* remaining count (0..3) */
	leaq	(%r11,%r14,8), %r11		/* advance x pointer */
	leaq	(%r12,%r14,8), %r12		/* advance y pointer */

	movq	%rdx, %r13
	xorq	%r14, %r14

.Lscalar_rem:
	movsd	(%r11,%r14,8), %xmm1
	mulsd	%xmm0, %xmm1		/* a * x[i] */
	addsd	(%r12,%r14,8), %xmm1	/* + y[i] */
	movsd	%xmm1, (%r12,%r14,8)
	incq	%r14
	decq	%r13
	jnz	.Lscalar_rem
	jmp	.Ldone

.scalar_only:
	/* n < 4, scalar loop */
	movq	%r10, %r13
	xorq	%r14, %r14
.Lscalar_all:
	movsd	(%r11,%r14,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r12,%r14,8), %xmm1
	movsd	%xmm1, (%r12,%r14,8)
	incq	%r14
	decq	%r13
	jnz	.Lscalar_all

.Ldone:
	addq	$8, %rsp
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	axpy, .-axpy
