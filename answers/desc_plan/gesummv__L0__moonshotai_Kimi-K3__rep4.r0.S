/*
 * gesummv(size_t n, double alpha, double beta,
 *         const double *A, const double *B,
 *         double *tmp, const double *x, double *y)
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax), AVX (no FMA, no AVX-512).
 *
 * Register map:
 *   rdi = n                (never modified)
 *   xmm0 = alpha           (never modified)
 *   xmm1 = beta            (never modified)
 *   rsi = rolling row pointer into A (advanced by 8*n per row)
 *   rdx = rolling row pointer into B (advanced by 8*n per row)
 *   rcx = tmp base
 *   r8  = x base
 *   r9  = y base
 *   rax = n & -4           (vector-loop bound)
 *   r10 = j (column index)
 *   r11 = i (row index)
 *   ymm8/ymm9 = 4-lane dot-product accumulators for A/x and B/x
 *   ymm2/ymm3/ymm4, xmm10/xmm11/xmm12 = scratch
 *
 * No callee-saved registers are used: empty prologue, no stack frame,
 * no calls (leaf function).
 */
	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n rounded down to multiple of 4 */
	xorl	%r11d, %r11d		/* i = 0 */

.Lrow:
	/* ---- per row: t = A[i] . x , s = B[i] . x ---- */
	vxorpd	%ymm8, %ymm8, %ymm8	/* t accumulator */
	vxorpd	%ymm9, %ymm9, %ymm9	/* s accumulator */
	xorl	%r10d, %r10d		/* j = 0 */

	cmpq	%rax, %r10
	jae	.Ltail			/* n < 4: skip vector loop and reductions */

	/* ---- vector loop: 4 columns per iteration ---- */
.Lvec:
	vmovupd	(%r8,%r10,8), %ymm2	/* x[j..j+3] (loaded once, used twice) */
	vmovupd	(%rsi,%r10,8), %ymm3	/* A[i*n + j .. j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm8, %ymm8	/* t_acc += A * x */
	vmovupd	(%rdx,%r10,8), %ymm4	/* B[i*n + j .. j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm9, %ymm9	/* s_acc += B * x */
	addq	$4, %r10
	cmpq	%rax, %r10
	jb	.Lvec

	/* ---- horizontal reduction of ymm8 to a scalar in xmm8[63:0] ---- */
	vextractf128	$1, %ymm8, %xmm10
	vaddpd	%xmm10, %xmm8, %xmm8
	vunpckhpd	%xmm8, %xmm8, %xmm10
	vaddsd	%xmm10, %xmm8, %xmm8	/* scalar t */
	/* ---- horizontal reduction of ymm9 to a scalar in xmm9[63:0] ---- */
	vextractf128	$1, %ymm9, %xmm11
	vaddpd	%xmm11, %xmm9, %xmm9
	vunpckhpd	%xmm9, %xmm9, %xmm11
	vaddsd	%xmm11, %xmm9, %xmm9	/* scalar s */

	/* ---- scalar tail: remaining 0..3 columns ---- */
.Ltail:
	cmpq	%rdi, %r10
	jae	.Lfin
	vmovsd	(%r8,%r10,8), %xmm2	/* x[j] */
	vmovsd	(%rsi,%r10,8), %xmm3	/* A[i*n + j] */
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm8, %xmm8	/* t += A[i][j] * x[j] */
	vmovsd	(%rdx,%r10,8), %xmm4	/* B[i*n + j] */
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9	/* s += B[i][j] * x[j] */
	incq	%r10
	jmp	.Ltail

	/* ---- store row results ---- */
.Lfin:
	vmovsd	%xmm8, (%rcx,%r11,8)	/* tmp[i] = t */
	vmulsd	%xmm8, %xmm0, %xmm12	/* alpha * t */
	vmulsd	%xmm9, %xmm1, %xmm10	/* beta * s */
	vaddsd	%xmm10, %xmm12, %xmm12
	vmovsd	%xmm12, (%r9,%r11,8)	/* y[i] = alpha*t + beta*s */

	/* ---- advance to next row ---- */
	leaq	(%rsi,%rdi,8), %rsi	/* A += n elements */
	leaq	(%rdx,%rdi,8), %rdx	/* B += n elements */
	incq	%r11
	cmpq	%rdi, %r11
	jb	.Lrow			/* n >= 1, so do-while entry was safe */

	vzeroupper
	ret
	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
