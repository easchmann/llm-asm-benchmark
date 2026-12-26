/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
 * A is m x n, row-major: A[i*n+j].
 * Instruction set: SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 * Leaf function; callee-saved registers used: rbx, r12.
 */
	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%r12

	/* rbx = n4 = n & -4   (limit of 4-wide vector loops)
	 * r12 = n8 = n & -8   (limit of 8-wide dot-product main loop) */
	movq	%rsi, %rbx
	andq	$-4, %rbx
	movq	%rsi, %r12
	andq	$-8, %r12

	/* ---- Phase 0: y[0..n-1] = 0.0 ---- */
	xorl	%r11d, %r11d			/* j = 0 */
	vxorpd	%ymm3, %ymm3, %ymm3		/* 0.0 */
.Lzero_vec:
	cmpq	%rbx, %r11
	jae	.Lzero_scalar
	vmovupd	%ymm3, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rsi, %r11
	jae	.Lzero_done
	vmovsd	%xmm3, (%r8,%r11,8)
	incq	%r11
	jmp	.Lzero_scalar
.Lzero_done:

	/* ---- Outer loop over i (r10) ---- */
	xorl	%r10d, %r10d			/* i = 0 */
.Louter:
	cmpq	%rdi, %r10
	jae	.Lepilogue

	/* rax = pA = A + i*n  (element pointer; *8 scaling at use) */
	movq	%r10, %rax
	imulq	%rsi, %rax
	leaq	(%rdx,%rax,8), %rax

	/* ---- Dot product: tmp[i] = dot(A row i, x) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0		/* accumulator 0 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* accumulator 1 */
	xorl	%r11d, %r11d			/* j = 0 */
.Ldot_main:					/* 8 elements per iteration */
	cmpq	%r12, %r11
	jae	.Ldot_cleanup
	vmovupd	(%rax,%r11,8), %ymm2
	vmulpd	(%rcx,%r11,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rax,%r11,8), %ymm2
	vmulpd	32(%rcx,%r11,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$8, %r11
	jmp	.Ldot_main
.Ldot_cleanup:					/* 0 or 1 iteration of 4 */
	cmpq	%rbx, %r11
	jae	.Ldot_hsum
	vmovupd	(%rax,%r11,8), %ymm2
	vmulpd	(%rcx,%r11,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Ldot_cleanup
.Ldot_hsum:					/* reduce 4 lanes -> xmm0 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* {lo+hi} lanes */
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* scalar total in xmm0 */
.Ldot_tail:					/* 0..3 leftover elements */
	cmpq	%rsi, %r11
	jae	.Ldot_done
	vmovsd	(%rax,%r11,8), %xmm2
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r11
	jmp	.Ldot_tail
.Ldot_done:
	vmovsd	%xmm0, (%r9,%r10,8)		/* tmp[i] = dot result */
	vbroadcastsd	%xmm0, %ymm2		/* ymm2 = {t,t,t,t} (AVX2) */

	/* ---- y[j] += A[i*n+j] * tmp[i] ---- */
	xorl	%r11d, %r11d			/* j = 0 */
.Ly_vec:
	cmpq	%rbx, %r11
	jae	.Ly_scalar
	vmovupd	(%rax,%r11,8), %ymm3		/* A row chunk */
	vmulpd	%ymm2, %ymm3, %ymm3		/* A * tmp[i] */
	vaddpd	(%r8,%r11,8), %ymm3, %ymm3	/* + y */
	vmovupd	%ymm3, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Ly_vec
.Ly_scalar:
	cmpq	%rsi, %r11
	jae	.Ly_done
	vmovsd	(%rax,%r11,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r8,%r11,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r11,8)
	incq	%r11
	jmp	.Ly_scalar
.Ly_done:

	incq	%r10
	jmp	.Louter

.Lepilogue:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
