/* jacobi1d: tsteps steps of a 3-point Jacobi stencil.
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64 ABI)
 *
 * Each step performs:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
 * Boundary elements A[0], A[n-1], B[0], B[n-1] are never written.
 *
 * Uses AVX (4 doubles per vector) with scalar tails.  Division by 3.0
 * is used (not multiplication by 1/3) so results match IEEE rounding
 * of the C expression exactly.
 */
	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	vbroadcastsd	.LC3(%rip), %ymm5	/* ymm5 = {3.0, 3.0, 3.0, 3.0} */
	leaq	-5(%rsi), %r10		/* r10 = n-5: vector loop runs while i < r10  */
					/*       (guarantees i+3 <= n-2)              */
	leaq	-2(%rsi), %r11		/* r11 = n-2: last interior index            */

	/* tsteps >= 1, so a decrementing loop is safe */
.Ltime:
	/* ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---- */
	movl	$1, %r8d
	cmpq	%r10, %r8
	jge	.Lp1tail
	.p2align 4
.Lp1vec:
	vmovupd	-8(%rdx,%r8,8), %ymm0	/* A[i-1] */
	vmovupd	(%rdx,%r8,8), %ymm1	/* A[i]   */
	vmovupd	8(%rdx,%r8,8), %ymm2	/* A[i+1] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%r8,8)	/* B[i] */
	addq	$4, %r8
	cmpq	%r10, %r8
	jl	.Lp1vec
.Lp1tail:
	cmpq	%r11, %r8
	jg	.Lp1done
	.p2align 4
.Lp1scalar:
	vmovsd	-8(%rdx,%r8,8), %xmm0
	vaddsd	(%rdx,%r8,8), %xmm0, %xmm0
	vaddsd	8(%rdx,%r8,8), %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r8,8)
	incq	%r8
	cmpq	%r11, %r8
	jle	.Lp1scalar
.Lp1done:

	/* ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---- */
	movl	$1, %r8d
	cmpq	%r10, %r8
	jge	.Lp2tail
	.p2align 4
.Lp2vec:
	vmovupd	-8(%rcx,%r8,8), %ymm0	/* B[i-1] */
	vmovupd	(%rcx,%r8,8), %ymm1	/* B[i]   */
	vmovupd	8(%rcx,%r8,8), %ymm2	/* B[i+1] */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm5, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%r8,8)	/* A[i] */
	addq	$4, %r8
	cmpq	%r10, %r8
	jl	.Lp2vec
.Lp2tail:
	cmpq	%r11, %r8
	jg	.Lp2done
	.p2align 4
.Lp2scalar:
	vmovsd	-8(%rcx,%r8,8), %xmm0
	vaddsd	(%rcx,%r8,8), %xmm0, %xmm0
	vaddsd	8(%rcx,%r8,8), %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%r8,8)
	incq	%r8
	cmpq	%r11, %r8
	jle	.Lp2scalar
.Lp2done:

	decq	%rdi
	jnz	.Ltime

	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC3:
	.quad	0x4008000000000000	/* 3.0 */

	.section	.note.GNU-stack,"",@progbits
