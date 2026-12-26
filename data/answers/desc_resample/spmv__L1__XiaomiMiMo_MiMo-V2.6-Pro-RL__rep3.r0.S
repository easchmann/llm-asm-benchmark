	.file	"spmv.S"
	.text

/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * SysV AMD64:  rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
 *              r8=val, r9=x, [rsp+8]=y
 *
 * y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * Inner loop: 4 nonzeros at a time.  The 4 column indices are loaded as
 * 64-bit integers, the 4 x[] elements are gathered with independent scalar
 * loads (they have no relation to each other, so they overlap well),
 * they are packed into one ymm register with two UNPCKLPD + one
 * VINSERTF128, and multiplied/added against 4 contiguous val[] elements
 * loaded with a single VMOVUPD.  A scalar tail handles 0..3 leftovers.
 * Uses only SSE2/AVX/AVX2, no external calls.
 */

	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %rbx		/* y                       */
	movq	%r9, %r12		/* x base                  */

	.p2align 4
.Lrow:
	movq	(%rdx), %rax		/* first = rowptr[i]       */
	movq	8(%rdx), %r10		/* last  = rowptr[i+1]     */
	addq	$8, %rdx
	subq	%rax, %r10		/* nnz   = last - first    */
	leaq	(%rcx,%rax,8), %r13	/* &col[first]             */
	leaq	(%r8,%rax,8), %r14	/* &val[first]             */
	movq	%r10, %r15		/* nnz counter             */

	vxorpd	%xmm8, %xmm8, %xmm8	/* scalar tail accumulator */
	vxorpd	%ymm7, %ymm7, %ymm7	/* vector accumulator      */

	cmpq	$4, %r15
	jb	.Ltail			/* rows with < 4 nonzeros  */

	.p2align 4
.Lmain:					/* process 4 nonzeros      */
	movq	0(%r13), %rax		/* col indices             */
	movq	8(%r13), %r10
	movq	16(%r13), %r11
	movq	24(%r13), %rsi

	vmovsd	(%r12,%rax,8), %xmm0	/* x[col[k+0]]             */
	vmovsd	(%r12,%r10,8), %xmm1	/* x[col[k+1]]             */
	vmovsd	(%r12,%r11,8), %xmm2	/* x[col[k+2]]             */
	vmovsd	(%r12,%rsi,8), %xmm3	/* x[col[k+3]]             */

	vmovupd	(%r14), %ymm4		/* val[k..k+3] (contiguous) */

	vunpcklpd %xmm1, %xmm0, %xmm0	/* [x0, x1]                */
	vunpcklpd %xmm3, %xmm2, %xmm2	/* [x2, x3]                */
	vinsertf128 $1, %xmm2, %ymm0, %ymm0	/* [x0,x1,x2,x3]    */

	vmulpd	%ymm4, %ymm0, %ymm0	/* val[] * x[]             */
	vaddpd	%ymm0, %ymm7, %ymm7	/* accumulate              */

	addq	$32, %r13
	addq	$32, %r14
	subq	$4, %r15
	cmpq	$4, %r15
	jae	.Lmain

	.p2align 4
.Ltail:					/* 0 .. 3 leftovers        */
	testq	%r15, %r15
	jz	.Lendrow
.Ltailloop:
	movq	(%r13), %rax
	vmovsd	(%r12,%rax,8), %xmm0	/* x[col[k]]               */
	vmulsd	(%r14), %xmm0, %xmm0	/* * val[k]                */
	vaddsd	%xmm0, %xmm8, %xmm8
	addq	$8, %r13
	addq	$8, %r14
	decq	%r15
	jnz	.Ltailloop

.Lendrow:				/* horizontal sum -> y[i]  */
	vextractf128 $1, %ymm7, %xmm1	/* upper half              */
	vaddpd	%xmm7, %xmm1, %xmm1	/* [s0+s2, s1+s3]          */
	vunpckhpd %xmm1, %xmm1, %xmm0	/* xmm0.low = s1+s3        */
	vaddsd	%xmm1, %xmm0, %xmm0	/* s0+s1+s2+s3             */
	vaddsd	%xmm8, %xmm0, %xmm0	/* + scalar tail           */
	vmovsd	%xmm0, (%rbx)

	addq	$8, %rbx
	decq	%rdi
	jnz	.Lrow

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
