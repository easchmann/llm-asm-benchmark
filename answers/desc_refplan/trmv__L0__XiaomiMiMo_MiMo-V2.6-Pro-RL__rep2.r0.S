/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
 *
 * L is row-major n x n, only entries with j <= i belong to the matrix.
 * Vector loop covers columns 0 .. ((i+1) & -4) - 1, i.e. it never touches
 * a column index > i, so the garbage above the diagonal is never read.
 * The remaining columns of the row are handled by a scalar loop.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	xorq	%r8, %r8		/* r8 = i = 0 */

.Lrow:
	/* r10 = i + 1 = number of valid entries in this row */
	leaq	1(%r8), %r10
	/* r11 = (i+1) & -4 = highest multiple of 4 that is <= i+1 */
	movq	%r10, %r11
	andq	$-4, %r11

	vpxor	%ymm0, %ymm0, %ymm0	/* row accumulator */

	xorq	%r9, %r9		/* j = 0 */
	cmpq	%r11, %r9
	jae	.Lreduce		/* no full 4-element block */

	/* vector part: j = 0, 4, 8, ... < r11  (all columns <= i) */
.Lvec:
	vmovupd	(%rsi,%r9,8), %ymm1		/* L[i][j..j+3] */
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	/* * x[j..j+3] */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jb	.Lvec

	/* horizontal reduce of ymm0 -> scalar in xmm0[0] */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* [l0+l2, l1+l3] */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* both lanes = high qword */
	vaddsd	%xmm1, %xmm0, %xmm0	/* total of all 4 lanes */

	cmpq	%r10, %r9
	jae	.Lstore			/* tail already empty */

	/* scalar tail: j = (i+1 & -4) .. i */
.Lscalar:
	vmovsd	(%rsi,%r9,8), %xmm1
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	cmpq	%r10, %r9
	jb	.Lscalar

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	/* y[i] = sum */

	leaq	(%rsi,%rdi,8), %rsi	/* row pointer += 8*n */
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret

	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
