/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower-triangular matrix-vector product, L stored row-major (n x n),
 * only elements with j <= i are meaningful.
 *
 * System V AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Per row i (loop variable m = i+1, 1 <= m <= n):
 *    q = m >> 2   vector chunks of 4 doubles (AVX, 256 bit)
 *    r = m & 3    scalar tail (0..3 elements)
 *    y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * No stack usage, no callee-saved registers touched, no calls.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	/* rdi = n (constant), rsi = row pointer pL, rdx = x base, rcx = pY */
	movq	$1, %r8			/* m = i + 1, runs 1 .. n  (n >= 1) */

.Lrow:
	movq	%r8, %r9
	shrq	$2, %r9			/* r9 = q = m >> 2   (vector chunks)  */
	movq	%r8, %rax
	andq	$3, %rax		/* rax = r = m & 3   (tail elements)  */

	vxorpd	%ymm0, %ymm0, %ymm0	/* 4 accumulator lanes = 0           */

	movq	%rsi, %r10		/* r10 = &L[i*n]                     */
	movq	%rdx, %r11		/* r11 = x                           */

	testq	%r9, %r9
	jz	.Lreduce		/* nothing to vectorise              */

	.align	16
.Lvec:
	vmovupd	(%r10), %ymm1		/* 4 doubles from current L row      */
	vmovupd	(%r11), %ymm2		/* 4 doubles from x                  */
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r10		/* 4 * 8 bytes                       */
	addq	$32, %r11
	decq	%r9
	jnz	.Lvec

.Lreduce:
	/* ymm0 = [a0,a1,a2,a3]  ->  xmm0[63:0] = a0+a1+a2+a3          */
	vextractf128	$1, %ymm0, %xmm1	/* xmm1 = [a2,a3]         */
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2, a1+a3]         */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* both lanes = total     */

	testq	%rax, %rax
	jz	.Lstore			/* no tail elements                  */

	/* r10/r11 already point at the first tail element            */
	.align	16
.Ltail:
	vmovsd	(%r10), %xmm1
	vmulsd	(%r11), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r10		/* 1 double                          */
	addq	$8, %r11
	decq	%rax
	jnz	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx)		/* y[i]                              */
	addq	$8, %rcx		/* next output element               */
	leaq	(%rsi,%rdi,8), %rsi	/* pL += 8*n  (next row)             */
	incq	%r8			/* m = i + 1 for the next row          */
	cmpq	%rdi, %r8
	jle	.Lrow			/* while m <= n                      */

	vzeroupper
	ret

	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
