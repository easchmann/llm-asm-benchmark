/*
 * trmv(long n, const double *L, const double *x, double *y)
 *
 *   Computes  y = L * x  with L an n x n lower-triangular matrix stored
 *   row-major (element (i,j) at L[i*n + j]); only entries with j <= i are
 *   meaningful:
 *
 *      y[i] = sum_{j=0}^{i} L[i*n + j] * x[j],    i = 0 .. n-1
 *
 * System V AMD64:   %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * Strategy: one row at a time, the dot product of the row with x[0..i] is
 * accumulated in four 256-bit (4 doubles) AVX registers, 16 elements per
 * main-loop iteration.  The leftover 4-up to 15 elements are handled by a
 * shorter 4-wide loop, and the last 1..3 elements by scalar SSE2-style
 * ops.  All loads stay inside the meaningful part of the matrix, so the
 * garbage above the diagonal is never touched.
 *
 * Uses only SSE2/AVX instructions (no AVX-512, no FMA), calls nobody,
 * needs no stack and no callee-saved registers.
 */

	.text
	.globl	trmv
	.type	trmv,@function
	.p2align	4

trmv:
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rcx, %r11		/* r11 = walking pointer into y   */
	movq	%rdi, %r9
	salq	$3, %r9			/* r9  = 8*n = bytes per row of L */
	xorl	%r8d, %r8d		/* r8  = row index i             */
					/* rsi = pointer to L[i][0]      */
					/* rdx = x (base), rdi = n       */
	.p2align	4
.Lrow:
	leaq	1(%r8), %rcx		/* rcx  = k = i+1 terms in this row */
	movq	%rsi, %rax		/* rax  = walking pointer in L row  */
	movq	%rdx, %r10		/* r10  = walking pointer in x      */

	vxorpd	%xmm12, %xmm12, %xmm12	/* scalar accumulator (tail)     */
	vxorpd	%ymm8, %ymm8, %ymm8	/* four vector accumulators      */
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11

	cmpq	$16, %rcx
	jb	.Lmid

	.p2align	4
.Lmain:					/* 16 elements per pass */
	vmovupd	(%rax), %ymm0
	vmulpd	(%r10), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm8, %ymm8

	vmovupd	32(%rax), %ymm0
	vmulpd	32(%r10), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm9, %ymm9

	vmovupd	64(%rax), %ymm0
	vmulpd	64(%r10), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm10, %ymm10

	vmovupd	96(%rax), %ymm0
	vmulpd	96(%r10), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm11, %ymm11

	addq	$128, %rax
	addq	$128, %r10
	subq	$16, %rcx
	cmpq	$16, %rcx
	jae	.Lmain

.Lmid:					/* 4 elements per pass */
	cmpq	$4, %rcx
	jb	.Ltail

.Lmid_loop:
	vmovupd	(%rax), %ymm0
	vmulpd	(%r10), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm8, %ymm8
	addq	$32, %rax
	addq	$32, %r10
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lmid_loop

.Ltail:					/* 1..3 remaining elements */
	testq	%rcx, %rcx
	jz	.Lreduce

.Ltail_loop:
	vmovsd	(%rax), %xmm0
	vmulsd	(%r10), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12
	addq	$8, %rax
	addq	$8, %r10
	decq	%rcx
	jnz	.Ltail_loop

.Lreduce:				/* horizontal sum of the accumulators */
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm8, %ymm8	/* ymm8 = 4 partial sums */

	vextractf128 $1, %ymm8, %xmm9	/* [p2,p3]                */
	vaddpd	%xmm9, %xmm8, %xmm8	/* [p0+p2, p1+p3]         */
	vshufpd	$1, %xmm8, %xmm8, %xmm9	/* [p1+p3, p0+p2]         */
	vaddsd	%xmm9, %xmm8, %xmm8	/* full vector sum        */
	vaddsd	%xmm12, %xmm8, %xmm8	/* plus scalar tail       */
	vmovsd	%xmm8, (%r11)

	addq	$8, %r11		/* next entry of y  */
	addq	%r9, %rsi		/* next row of L    */
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Lrow

.Lret:
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
