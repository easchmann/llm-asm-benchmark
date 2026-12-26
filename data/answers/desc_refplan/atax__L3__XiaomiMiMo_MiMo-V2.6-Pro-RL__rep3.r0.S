/*
 * atax(m, n, A, x, y, tmp):
 *   tmp = A * x      (m-vector)
 *   y   = A^T * tmp  (n-vector)
 *
 * x86-64 System V, GNU assembler (AT&T), AVX/AVX2 allowed, no FMA, no AVX-512.
 */

	.file	"atax.S"
	.text
	.globl	atax
	.type	atax, @function
	.p2align	4
atax:
	/* Arguments:
	 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
	 * rdx  : pointer to the current row of A (advances by 8*n per row)
	 * r9   : pointer to tmp[i]          (advances by 8 per row)
	 * r10  : column index j
	 * r11  : n & -4  (vector part length, multiple of 4)
	 */

	movq	%rsi, %r11
	andq	$-4, %r11

	/* -----------------------------------------------------------------
	 * Clear y (its initial contents are undefined)
	 * ----------------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0		/* all-zero vector */
	xorl	%r10d, %r10d			/* j = 0 */
	cmpq	%r11, %r10
	jae	.Lclear_scalar

	.p2align	4
.Lclear_vec:
	vmovupd	%ymm0, (%r8,%r10,8)		/* y[j..j+3] = 0 */
	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lclear_vec

.Lclear_scalar:
	cmpq	%rsi, %r10
	jae	.Lrow_loop
.Lclear_scalar_loop:
	movq	$0, (%r8,%r10,8)		/* y[j] = 0 */
	addq	$1, %r10
	cmpq	%rsi, %r10
	jb	.Lclear_scalar_loop

	/* -----------------------------------------------------------------
	 * Row loop: tmp[i] = A[i] . x ; then y += tmp[i] * A[i]
	 * ----------------------------------------------------------------- */
	.p2align	4
.Lrow_loop:
	/* ---- tmp[i] = sum_j A[i][j] * x[j] ---- */
	vpxor	%ymm1, %ymm1, %ymm1		/* 4 partial sums */
	xorl	%r10d, %r10d
	cmpq	%r11, %r10
	jae	.Ldot_reduce

	.p2align	4
.Ldot_vec:
	vmovupd	(%rdx,%r10,8), %ymm0		/* A[i][j..j+3] */
	vmovupd	(%rcx,%r10,8), %ymm2		/* x[j..j+3]   */
	vmulpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Ldot_vec

.Ldot_reduce:
	/* reduce the four lanes to one scalar in the low double of xmm1
	 * (still all zeros if the vector loop was skipped) */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vpermilpd	$1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	/* scalar tail: j = n & -4 .. n-1 */
	cmpq	%rsi, %r10
	jae	.Ldot_store
.Ldot_scalar:
	vmovsd	(%rdx,%r10,8), %xmm0		/* A[i][j] */
	vmulsd	(%rcx,%r10,8), %xmm0, %xmm0	/* * x[j]  */
	vaddsd	%xmm0, %xmm1, %xmm1
	addq	$1, %r10
	cmpq	%rsi, %r10
	jb	.Ldot_scalar

.Ldot_store:
	vmovsd	%xmm1, (%r9)			/* tmp[i] = s */

	/* ---- y[j] += s * A[i][j] ---- */
	vbroadcastsd	(%r9), %ymm1		/* s in all four lanes */
	xorl	%r10d, %r10d
	cmpq	%r11, %r10
	jae	.Ly_scalar

	.p2align	4
.Ly_vec:
	vmovupd	(%rdx,%r10,8), %ymm0		/* A[i][j..j+3] */
	vmulpd	%ymm1, %ymm0, %ymm0		/* * s */
	vmovupd	(%r8,%r10,8), %ymm2		/* y[j..j+3] */
	vaddpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Ly_vec

.Ly_scalar:
	cmpq	%rsi, %r10
	jae	.Lrow_next
.Ly_scalar_loop:
	vmovsd	(%rdx,%r10,8), %xmm0		/* A[i][j] */
	vmulsd	%xmm1, %xmm0, %xmm0		/* * s */
	vaddsd	(%r8,%r10,8), %xmm0, %xmm0	/* + y[j] */
	vmovsd	%xmm0, (%r8,%r10,8)
	addq	$1, %r10
	cmpq	%rsi, %r10
	jb	.Ly_scalar_loop

.Lrow_next:
	leaq	(%rdx,%rsi,8), %rdx		/* next row: A += 8*n */
	addq	$8, %r9				/* next tmp[i] */
	decq	%rdi
	jg	.Lrow_loop

	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
