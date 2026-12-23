	.text

	/*
	 * Compute Z = X * Y, where:
	 *   X is N x K, Y is K x M, and Z is N x M.
	 *
	 * The macro arguments are frame offsets holding N, M, K, X, Y, and Z.
	 * The innermost loop is vectorized across columns of Y and Z.
	 */
	.macro MM3_MATMUL noff, moff, koff, xoff, yoff, zoff
	movq	\noff(%rbp), %r12		/* N, remaining output rows */
	movq	\moff(%rbp), %r13		/* M */
	movq	\koff(%rbp), %r14		/* K */
	movq	\xoff(%rbp), %r15		/* current X row */
	movq	\yoff(%rbp), %rdi		/* Y base */
	movq	\zoff(%rbp), %rbx		/* current Z row */
	leaq	0(,%r13,8), %rsi		/* row stride: M * sizeof(double) */

.Lmm3_outer_\@:
	/* Clear the current output row. */
	movq	%rbx, %r9
	movq	%r13, %r10
	vxorpd	%ymm2, %ymm2, %ymm2

.Lmm3_zero16_\@:
	cmpq	$16, %r10
	jb	.Lmm3_zero4_\@
	vmovupd	%ymm2,   0(%r9)
	vmovupd	%ymm2,  32(%r9)
	vmovupd	%ymm2,  64(%r9)
	vmovupd	%ymm2,  96(%r9)
	addq	$128, %r9
	subq	$16, %r10
	jmp	.Lmm3_zero16_\@

.Lmm3_zero4_\@:
	cmpq	$4, %r10
	jb	.Lmm3_zero_tail_test_\@
	vmovupd	%ymm2, (%r9)
	addq	$32, %r9
	subq	$4, %r10
	jmp	.Lmm3_zero4_\@

.Lmm3_zero_tail_test_\@:
	testq	%r10, %r10
	jz	.Lmm3_k_setup_\@

.Lmm3_zero_scalar_\@:
	vmovsd	%xmm2, (%r9)
	addq	$8, %r9
	decq	%r10
	jnz	.Lmm3_zero_scalar_\@

.Lmm3_k_setup_\@:
	movq	%r15, %rdx			/* current element of X row */
	movq	%rdi, %r8			/* current Y row */
	movq	%r14, %rcx			/* remaining K iterations */

.Lmm3_k_loop_\@:
	vbroadcastsd	(%rdx), %ymm0
	movq	%rbx, %r9			/* Z column cursor */
	movq	%r8, %r11			/* Y column cursor */
	movq	%r13, %r10			/* remaining columns */

.Lmm3_vec16_\@:
	cmpq	$16, %r10
	jb	.Lmm3_vec4_\@

	vmovupd	  0(%r11), %ymm1
	vmovupd	 32(%r11), %ymm2
	vmovupd	 64(%r11), %ymm3
	vmovupd	 96(%r11), %ymm4

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4

	vaddpd	  0(%r9), %ymm1, %ymm1
	vaddpd	 32(%r9), %ymm2, %ymm2
	vaddpd	 64(%r9), %ymm3, %ymm3
	vaddpd	 96(%r9), %ymm4, %ymm4

	vmovupd	%ymm1,   0(%r9)
	vmovupd	%ymm2,  32(%r9)
	vmovupd	%ymm3,  64(%r9)
	vmovupd	%ymm4,  96(%r9)

	addq	$128, %r11
	addq	$128, %r9
	subq	$16, %r10
	jmp	.Lmm3_vec16_\@

.Lmm3_vec4_\@:
	cmpq	$4, %r10
	jb	.Lmm3_scalar_test_\@
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r9), %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)
	addq	$32, %r11
	addq	$32, %r9
	subq	$4, %r10
	jmp	.Lmm3_vec4_\@

.Lmm3_scalar_test_\@:
	testq	%r10, %r10
	jz	.Lmm3_next_k_\@

.Lmm3_scalar_loop_\@:
	vmovsd	(%r11), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r9), %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)
	addq	$8, %r11
	addq	$8, %r9
	decq	%r10
	jnz	.Lmm3_scalar_loop_\@

.Lmm3_next_k_\@:
	addq	$8, %rdx
	addq	%rsi, %r8
	decq	%rcx
	jnz	.Lmm3_k_loop_\@

	/* rdx is one element past the current X row. */
	movq	%rdx, %r15
	addq	%rsi, %rbx
	decq	%r12
	jnz	.Lmm3_outer_\@
	.endm


	.globl	mm3
	.type	mm3, @function
	.p2align	4
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$120, %rsp

	/* Register arguments. */
	movq	%rdi,  -48(%rbp)		/* ni */
	movq	%rsi,  -56(%rbp)		/* nj */
	movq	%rdx,  -64(%rbp)		/* nk */
	movq	%rcx,  -72(%rbp)		/* nl */
	movq	%r8,   -80(%rbp)		/* nm */
	movq	%r9,   -88(%rbp)		/* E */

	/* Arguments passed on the caller's stack. */
	movq	 16(%rbp), %rax
	movq	%rax,  -96(%rbp)		/* A */
	movq	 24(%rbp), %rax
	movq	%rax, -104(%rbp)		/* B */
	movq	 32(%rbp), %rax
	movq	%rax, -112(%rbp)		/* F */
	movq	 40(%rbp), %rax
	movq	%rax, -120(%rbp)		/* C */
	movq	 48(%rbp), %rax
	movq	%rax, -128(%rbp)		/* D */
	movq	 56(%rbp), %rax
	movq	%rax, -136(%rbp)		/* G */

	/* E[ni][nj] = A[ni][nk] * B[nk][nj]. */
	MM3_MATMUL -48, -56, -64, -96, -104, -88

	/* F[nj][nl] = C[nj][nm] * D[nm][nl]. */
	MM3_MATMUL -56, -72, -80, -120, -128, -112

	/* G[ni][nl] = E[ni][nj] * F[nj][nl]. */
	MM3_MATMUL -48, -72, -56, -88, -112, -136

	vzeroupper
	addq	$120, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
