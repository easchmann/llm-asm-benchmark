/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 calling convention:
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> xmm0 (low double)
 *
 * Computes the dot product sum_i x[i]*y[i] using double precision
 * SIMD (pd) instructions. Main loop handles 16 doubles per iteration
 * with 4 SIMD accumulators, then a 4-wide loop, then scalar remainder.
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	/* zero the four SIMD accumulators (double lanes) */
	vxorpd	%xmm8,  %xmm8,  %xmm8
	vxorpd	%xmm9,  %xmm9,  %xmm9
	vxorpd	%xmm10, %xmm10, %xmm10
	vxorpd	%xmm11, %xmm11, %xmm11

	xorq	%rax, %rax				/* element index */
	cmpq	$16, %rdi
	jl	.Ltail16

	/* main loop: 16 doubles per iteration (4 x (vmovupd + vmulpd)) */
.Lloop16:
	vmovupd	 (%rsi,%rax,8), %xmm0
	vmovupd	16(%rsi,%rax,8), %xmm1
	vmovupd	32(%rsi,%rax,8), %xmm2
	vmovupd	48(%rsi,%rax,8), %xmm3
	vmulpd	 (%rdx,%rax,8), %xmm0, %xmm0
	vmulpd	16(%rdx,%rax,8), %xmm1, %xmm1
	vmulpd	32(%rdx,%rax,8), %xmm2, %xmm2
	vmulpd	48(%rdx,%rax,8), %xmm3, %xmm3
	vaddpd	%xmm0,  %xmm8,  %xmm8
	vaddpd	%xmm1,  %xmm9,  %xmm9
	vaddpd	%xmm2,  %xmm10, %xmm10
	vaddpd	%xmm3,  %xmm11, %xmm11
	addq	$16, %rax
	subq	$16, %rdi
	cmpq	$16, %rdi
	jge	.Lloop16

	/* fewer than 16 elements left: process groups of 4 */
.Ltail16:
	cmpq	$4, %rdi
	jl	.Lscalar
.Lloop4:
	vmovupd	(%rsi,%rax,8), %xmm0
	vmulpd	(%rdx,%rax,8), %xmm0, %xmm0
	vaddpd	%xmm0, %xmm8, %xmm8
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

	/* horizontal reduction of the 4 accumulators (double lanes) */
.Lend:
	vaddpd	%xmm9,  %xmm8,  %xmm8		/* xmm8  += xmm9  */
	vaddpd	%xmm10, %xmm11, %xmm10		/* xmm10 += xmm11 */
	vaddpd	%xmm10, %xmm8,  %xmm8		/* xmm8  = [s0,s1,s2,s3] */
	vhaddpd	%xmm8, %xmm8, %xmm8		/* xmm8  = [s0+s1, s2+s3] */
	vhaddpd	%xmm8, %xmm8, %xmm8		/* xmm8  = [total, total] */
	vmovaps	%xmm8, %xmm0
	ret
	.size	dot, .-dot
