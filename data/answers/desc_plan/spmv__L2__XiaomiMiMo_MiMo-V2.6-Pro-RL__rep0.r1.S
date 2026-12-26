/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * y = M*x, M an nrows x ncols sparse matrix stored in CSR format.
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *
 * Leaf function: no calls, no stack spills, writes only into y[].
 * Uses VEX-encoded SSE/AVX scalar FP forms only (no gather), so nothing
 * exotic is required at build time.  Row sums are accumulated strictly in
 * increasing k order ("sum += val[k] * x[col[k]]"), which matches a naive
 * C implementation bit for bit; no re-association, no extended precision.
 *
 * Register map:
 *   %rbx   = x (fixed)
 *   %r12   = col (fixed)
 *   %r13   = val (fixed)
 *   %r14   = rowptr cursor (advances 8 B per row)
 *   %r15   = y cursor     (advances 8 B per row)
 *   %r11   = rows remaining
 *   %rax,%rcx,%rdx,%rsi,%rdi,%r8,%r9,%r10 = per-row temporaries
 *   %xmm1  = row accumulator, %xmm0/%xmm2/%xmm3/%xmm4 = temporaries
 *
 * ncols is never needed after entry: col[] entries are trusted to be in
 * [0, ncols) per the contract.
 */

	.text
	.globl	spmv
	.type	spmv,@function
spmv:
	/* %rdi=nrows %rsi=ncols %rdx=rowptr %rcx=col %r8=val %r9=x
	   y is the 7th argument => 8(%rsp) on entry (before any push). */
	movq	8(%rsp), %r15		/* r15 = y */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r14		/* r14 = rowptr cursor      */
	movq	%rcx, %r12		/* r12 = col                */
	movq	%r8,  %r13		/* r13 = val                */
	movq	%r9,  %rbx		/* rbx = x                  */
	movq	%rdi, %r11		/* r11 = rows remaining     */

	testq	%r11, %r11
	jle	.Ldone			/* defensive; nrows >= 1 assumed */

	.p2align 4
.Lrow:
	movq	(%r14), %rax		/* start = rowptr[i]        */
	movq	8(%r14), %r10		/* end   = rowptr[i+1]      */
	leaq	(%r13,%rax,8), %rsi	/* &val[start]              */
	leaq	(%r12,%rax,8), %rdx	/* &col[start]              */

	vxorpd	%xmm1, %xmm1, %xmm1	/* sum = +0.0               */

	movq	%r10, %rdi
	subq	%rax, %rdi		/* rdi = n = end - start    */
	jle	.Lstore			/* empty row -> y[i] = +0.0 */

	cmpq	$4, %rdi
	jl	.Ltail			/* 1..3 nonzeros: skip unrolled block */

	.p2align 4
.Lbig:					/* 4 nonzeros, sums taken in order */
	movq	(%rdx), %r8		/* col[k+0] */
	movq	8(%rdx), %r9		/* col[k+1] */
	movq	16(%rdx), %rax		/* col[k+2] */
	movq	24(%rdx), %rcx		/* col[k+3] */

	vmovsd	(%rsi), %xmm0		/* val[k+0] */
	vmovsd	8(%rsi), %xmm2		/* val[k+1] */
	vmovsd	16(%rsi), %xmm3		/* val[k+2] */
	vmovsd	24(%rsi), %xmm4		/* val[k+3] */

	vmulsd	(%rbx,%r8,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	vmulsd	(%rbx,%r9,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	(%rbx,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	(%rbx,%rcx,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1

	addq	$32, %rdx		/* 4 entries * 8 bytes */
	addq	$32, %rsi
	subq	$4, %rdi
	cmpq	$4, %rdi
	jge	.Lbig

.Ltail:
	testq	%rdi, %rdi
	jle	.Lstore			/* 0 elements left */

	.p2align 4
.Lsmall:
	movq	(%rdx), %rax		/* column index            */
	vmovsd	(%rsi), %xmm0		/* matrix value            */
	vmulsd	(%rbx,%rax,8), %xmm0, %xmm0	/* * x[col[k]]     */
	vaddsd	%xmm0, %xmm1, %xmm1	/* sum += ... (order kept) */
	addq	$8, %rdx
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lsmall

.Lstore:
	vmovsd	%xmm1, (%r15)		/* y[i] = sum              */
	addq	$8, %r15		/* next y element          */
	addq	$8, %r14		/* next rowptr entry       */
	decq	%r11
	jnz	.Lrow

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
