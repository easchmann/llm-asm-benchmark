/*	SpMV for a CSR matrix:  y = M*x
 *	void spmv(long nrows, long ncols, const long *rowptr,
 *	          const long *col, const double *val,
 *	          const double *x, double *y);
 *
 *	System V AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
 *	                r8=val, r9=x, 24(%rsp after pushes)=y
 */

	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	pushq	%rbx
	pushq	%r12

	/* r12 = 1 when x is too big for cache -> use software prefetch */
	xorl	%r12d, %r12d
	cmpq	$65536, %rsi		/* ncols */
	setge	%r12b

	movq	24(%rsp), %rsi		/* y */
	leaq	(%rsi,%rdi,8), %rbx	/* y_end = &y[nrows] */

	.p2align 4
.Lrow:
	movq	(%rdx), %rax		/* j  = rowptr[i]   */
	movq	8(%rdx), %r10		/* rowptr[i+1]      */
	addq	$8, %rdx		/* advance rowptr   */
	subq	%rax, %r10		/* n = nonzeros in row */
	jle	.Lzero			/* empty (or bogus) row */

	cmpq	$8, %r10
	jb	.Lsmall			/* n = 1..7: simple loop */

	/* ---- optional prefetch pass over x for long rows ---- */
	cmpq	$32, %r10
	jb	.Lcompute
	testq	%r12, %r12
	jz	.Lcompute

	leaq	(%rax,%r10), %r11	/* end = index one past the row */
	movq	%rax, %rdi		/* cursor */
	.p2align 4
.Lpf:
	movq	(%rcx,%rdi,8), %r10	/* col[k]  (n clobbered, restored below) */
	prefetcht0 (%r9,%r10,8)		/* x[col[k]] */
	addq	$2, %rdi
	cmpq	%r11, %rdi
	jb	.Lpf
	movq	%r11, %r10
	subq	%rax, %r10		/* restore n */

	/* ---- main kernel: 8 nonzeros per iteration, 4 accumulators ---- */
	.p2align 4
.Lcompute:
	vxorps	%xmm0, %xmm0, %xmm0
	vxorps	%xmm1, %xmm1, %xmm1
	vxorps	%xmm2, %xmm2, %xmm2
	vxorps	%xmm3, %xmm3, %xmm3

	.p2align 4
.Lloop8:
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	movq	8(%rcx,%rax,8), %r11
	vmovsd	8(%r8,%rax,8), %xmm5
	vmulsd	(%r9,%r11,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1

	movq	16(%rcx,%rax,8), %r11
	vmovsd	16(%r8,%rax,8), %xmm6
	vmulsd	(%r9,%r11,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

	movq	24(%rcx,%rax,8), %r11
	vmovsd	24(%r8,%rax,8), %xmm7
	vmulsd	(%r9,%r11,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	movq	32(%rcx,%rax,8), %r11
	vmovsd	32(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	movq	40(%rcx,%rax,8), %r11
	vmovsd	40(%r8,%rax,8), %xmm5
	vmulsd	(%r9,%r11,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm1, %xmm1

	movq	48(%rcx,%rax,8), %r11
	vmovsd	48(%r8,%rax,8), %xmm6
	vmulsd	(%r9,%r11,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2

	movq	56(%rcx,%rax,8), %r11
	vmovsd	56(%r8,%rax,8), %xmm7
	vmulsd	(%r9,%r11,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	addq	$8, %rax
	subq	$8, %r10
	cmpq	$8, %r10
	jae	.Lloop8

	/* combine the four partial sums */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	testq	%r10, %r10		/* 0..7 elements left */
	jz	.Lstore

	/* ---- scalar tail (also used for short rows) ---- */
	.p2align 4
.Ltail:
	movq	(%rcx,%rax,8), %r11
	vmovsd	(%r8,%rax,8), %xmm4
	vmulsd	(%r9,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	decq	%r10
	jnz	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rsi)		/* y[i] = sum  */
	addq	$8, %rsi
	cmpq	%rbx, %rsi
	jb	.Lrow
	jmp	.Ldone

.Lsmall:				/* 1..7 nonzeros */
	vxorps	%xmm0, %xmm0, %xmm0
	jmp	.Ltail

.Lzero:					/* empty row -> y[i] = 0 */
	vxorps	%xmm0, %xmm0, %xmm0
.Lstore0:
	jmp	.Lstore

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
