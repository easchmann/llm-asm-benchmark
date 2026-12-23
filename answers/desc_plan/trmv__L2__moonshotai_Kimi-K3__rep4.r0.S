	.text
	.globl	trmv
	.type	trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n
 *   rsi = L   (row-major n x n, lower triangle valid; becomes row pointer)
 *   rdx = x
 *   rcx = y   (becomes moving output pointer)
 *
 *   r8  = row stride in bytes (8*n)
 *   rax = i (row index, 0 .. n-1)
 *   r9  = row length (i+1), then remainder length (len & 3)
 *   r10 = vector trip count (len >> 2), counted down
 *   r11 = byte offset 8*j into current row / x
 *   ymm0/xmm0 = accumulator, xmm1 = temporary
 */
trmv:
	movq	%rdi, %r8
	shlq	$3, %r8			/* r8 = 8*n = row stride in bytes */
	xorl	%eax, %eax		/* i = 0 */

.Lrow:
	leaq	1(%rax), %r9		/* len = i + 1 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0.0 */
	xorl	%r11d, %r11d		/* j offset = 0 */

	movq	%r9, %r10
	shrq	$2, %r10		/* vector trips = len / 4 */
	je	.Lreduce		/* short row: skip vector loop */

.Lvec:					/* 4 doubles per iteration */
	vmovupd	(%rdx,%r11), %ymm1	/* x[j..j+3] */
	vmulpd	(%rsi,%r11), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r11
	decq	%r10
	jne	.Lvec

.Lreduce:				/* fold ymm0 lanes into scalar */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	andq	$3, %r9			/* remainder = len % 4 */
	je	.Lstore

.Ltail:					/* 1 double per iteration */
	vmovsd	(%rdx,%r11), %xmm1	/* x[j] */
	vmulsd	(%rsi,%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r11
	decq	%r9
	jne	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx)		/* y[i] = dot(row i, x) */
	addq	%r8, %rsi		/* next row of L */
	addq	$8, %rcx		/* next y element */
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
