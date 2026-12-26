/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Lower-triangular (row-major) matrix–vector product:
 *   for i = 0 .. n-1:
 *       y[i] = sum_{j=0..i} L[i*n+j] * x[j]
 *
 * System V ABI: rdi = n, rsi = L, rdx = x, rcx = y.
 * AVX (256-bit) is used for columns 0 .. ((i+1) & ~3); the remaining
 * entries of the row are handled with scalar SSE2 code.  Only caller
 * saved registers are used and no stack space is allocated.
 */

	.text
	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	xor	%r8, %r8			/* r8  = i = 0 */

.Lrow:						/* rsi points at row i of L */
	lea	1(%r8), %r10			/* r10 = i + 1 (used columns) */
	mov	%r10, %r11
	and	$-4, %r11			/* r11 = (i+1) & ~3 = # */

	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r9, %r9			/* r9  = j = 0 */
	cmp	%r11, %r9
	jae	.Lreduce			/* fewer than 4 columns */

	.p2align	4
.Lvec:						/* raster 4 columns */
	vmovupd	(%rsi,%r9,8), %ymm1		/* L[i][j..j+3]        */
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1	/* * x[j..j+3]         */
	vaddpd	%ymm1, %ymm0, %ymm0		/* accumulate (4 lanes) */
	add	$4, %r9
	cmp	%r11, %r9
	jb	.Lvec

.Lreduce:					/* horizontal sum of ymm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2, a1+a3]      */
	vpermilpd	$1, %xmm0, %xmm1	/* swap                */
	vaddsd	%xmm1, %xmm0, %xmm0		/* total in low element */

	cmp	%r10, %r9
	jae	.Lstore				/* nothing left (j == i+1) */

	.p2align	4
.Lscal:						/* tail: j = r11 .. i */
	vmovsd	(%rsi,%r9,8), %xmm1		/* L[i][j]             */
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r9
	cmp	%r10, %r9
	jb	.Lscal

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)		/* y[i] = sum          */
	lea	(%rsi,%rdi,8), %rsi		/* next row: + 8*n     */
	inc	%r8
	cmp	%rdi, %r8
	jb	.Lrow

	vzeroupper
	ret

	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
