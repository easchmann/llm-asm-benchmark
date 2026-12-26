	.text
	.globl	atax
	.type	atax, @function

/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Arguments (System V):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Register usage inside:
 *   rdx = pointer to current row of A (advances by 8*n per row)
 *   r9  = pointer to tmp[i]        (advances by 8 per row)
 *   rdi = remaining row counter    (counts down from m)
 *   r10 = column index j
 *   r11 = n rounded down to a multiple of 4 (end of vector part)
 * Only caller-saved registers are used.
 */
atax:
	movq	%rsi, %r11
	andq	$-4, %r11		/* r11 = n & -4 */

	/* ---- 1. y[j] = 0.0 for j in [0, n) ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r10d, %r10d		/* j = 0 */
.Lclear_vec:
	cmpq	%r11, %r10
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rsi, %r10
	jge	.Lclear_done
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lclear_scalar
.Lclear_done:

	/* ---- 2. row loop (m >= 1, so do-while) ---- */
.Lrow:
	/* 2a. dot product: s = sum_j A[i][j] * x[j] */
	vxorpd	%ymm1, %ymm1, %ymm1	/* 4-lane accumulator */
	xorl	%r10d, %r10d		/* j = 0 */
.Ldot_vec:
	cmpq	%r11, %r10
	jge	.Ldot_hsum
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	(%rcx,%r10,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %r10
	jmp	.Ldot_vec
.Ldot_hsum:
	/* reduce 4 lanes of ymm1 to one scalar in xmm1 */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1	/* [lo+hi0, hi+hi1] */
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1	/* total in low lane */
.Ldot_scalar:
	cmpq	%rsi, %r10
	jge	.Ldot_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	(%rcx,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$1, %r10
	jmp	.Ldot_scalar
.Ldot_done:
	/* 2b. tmp[i] = s */
	vmovsd	%xmm1, (%r9)
	vbroadcastsd	(%r9), %ymm3	/* broadcast s to 4 lanes */

	/* 2c. y[j] += A[i][j] * s for j in [0, n) */
	xorl	%r10d, %r10d		/* j = 0 */
.Lupd_vec:
	cmpq	%r11, %r10
	jge	.Lupd_scalar
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	(%r8,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%rsi, %r10
	jge	.Lupd_done
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	(%r8,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	addq	$1, %r10
	jmp	.Lupd_scalar
.Lupd_done:
	/* 2d. advance to the next row */
	leaq	(%rdx,%rsi,8), %rdx	/* rdx += 8*n */
	addq	$8, %r9			/* r9  += 8   */
	subq	$1, %rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
