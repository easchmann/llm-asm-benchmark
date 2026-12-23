/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 calling convention:
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> xmm0
 *
 * Computes the dot product sum_i x[i]*y[i].
 * Main loop handles 16 doubles per iteration with 4 SIMD accumulators,
 * then a 4-wide loop, then scalar handling for the remainder.
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	/* zero the four SIMD accumulators */
	vxorps	%xmm8,  %xmm8,  %xmm8
	vxorps	%xmm9,  %xmm9,  %xmm9
	vxorps	%xmm10, %xmm10, %xmm10
	vxorps	%xmm11, %xmm11, %xmm11

	xorq	%rax, %rax				/* element index */
	cmpq	$16, %rdi
	jl	.Ltail16

	/* main loop: 16 doubles per iteration (4 x (vmovups + vmulps)) */
.Lloop16:
	vmovups	 (%rsi,%rax,8), %xmm0
	vmovups	16(%rsi,%rax,8), %xmm1
	vmovups	32(%rsi,%rax,8), %xmm2
	vmovups	48(%rsi,%rax,8), %xmm3
	vmulps	 (%rdx,%rax,8), %xmm0, %xmm0
	vmulps	16(%rdx,%rax,8), %xmm1, %xmm1
	vmulps	32(%rdx,%rax,8), %xmm2, %xmm2
	vmulps	48(%rdx,%rax,8), %xmm3, %xmm3
	vaddps	%xmm0,  %xmm8,  %xmm8
	vaddps	%xmm1,  %xmm9,  %xmm9
	vaddps	%xmm2,  %xmm10, %xmm10
	vaddps	%xmm3,  %xmm11, %xmm11
	addq	$16, %rax
	subq	$16, %rdi
	cmpq	$16, %rdi
	jge	.Lloop16

	/* fewer than 16 elements left: process groups of 4 */
.Ltail16:
	cmpq	$4, %rdi
	jl	.Lscalar
.Lloop4:
	vmovups	(%rsi,%rax,8), %xmm0
	vmulps	(%rdx,%rax,8), %xmm0, %xmm0
	vaddps	%xmm0, %xmm8, %xmm8
	addq	$4, %rax
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lloop4

	/* scalar remainder (adds into lane 0 of the accumulator only) */
.Lscalar:
	testq	%rdi, %rdi
	jz	.Lend
	vmovsd	(%rsi,%rax,8), %xmm0
	vmulsd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm8, %xmm8
	incq	%rax
	decq	%rdi
	jmp	.Lscalar

	/* horizontal reduction of the 4 accumulators */
.Lend:
	vaddps	%xmm9,  %xmm8,  %xmm8		/* xmm8  += xmm9  */
	vaddps	%xmm10, %xmm11, %xmm10		/* xmm10 += xmm11 */
	vaddps	%xmm10, %xmm8,  %xmm8		/* xmm8  += xmm10 */
	vhaddps	%xmm8, %xmm8, %xmm8
	vhaddps	%xmm8, %xmm8, %xmm8
	vmovaps	%xmm8, %xmm0
	ret
	.size	dot, .-dot
