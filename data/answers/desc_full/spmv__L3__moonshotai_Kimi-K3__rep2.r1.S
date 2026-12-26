/*
 * spmv: CSR sparse matrix times dense vector.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, 8(%rsp) = y
 *
 * Implementation notes:
 *   - No gather instructions (portability of assembly).
 *   - Inner loop unrolled 8x with 8 independent scalar accumulators
 *     (xmm0-xmm7) to hide FP add latency; temps xmm8-xmm15.
 *   - rbx is used as the column-index scratch register (saved/restored).
 */
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		/* r10 = y */
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do if nrows <= 0 */

	pushq	%rbx
	movq	(%rdx), %r11		/* j = rowptr[0] */
	xorl	%eax, %eax		/* i = 0 */

	.p2align 4
.Lrow_loop:
	movq	8(%rdx,%rax,8), %rsi	/* rsi = end = rowptr[i+1] */

	vxorpd	%xmm0, %xmm0, %xmm0	/* 8 accumulators = 0 */
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7

	leaq	8(%r11), %rbx
	cmpq	%rsi, %rbx
	jg	.Ltail_test		/* fewer than 8 nnz left in row */

	/* main loop: 8 nonzeros per iteration */
	.p2align 4
.Lloop8:
	movq	(%rcx,%r11,8), %rbx	/* col[j+0] */
	vmovsd	(%r8,%r11,8), %xmm8	/* val[j+0] */
	vmulsd	(%r9,%rbx,8), %xmm8, %xmm8

	movq	8(%rcx,%r11,8), %rbx	/* col[j+1] */
	vmovsd	8(%r8,%r11,8), %xmm9
	vmulsd	(%r9,%rbx,8), %xmm9, %xmm9

	movq	16(%rcx,%r11,8), %rbx	/* col[j+2] */
	vmovsd	16(%r8,%r11,8), %xmm10
	vmulsd	(%r9,%rbx,8), %xmm10, %xmm10

	movq	24(%rcx,%r11,8), %rbx	/* col[j+3] */
	vmovsd	24(%r8,%r11,8), %xmm11
	vmulsd	(%r9,%rbx,8), %xmm11, %xmm11

	movq	32(%rcx,%r11,8), %rbx	/* col[j+4] */
	vmovsd	32(%r8,%r11,8), %xmm12
	vmulsd	(%r9,%rbx,8), %xmm12, %xmm12

	movq	40(%rcx,%r11,8), %rbx	/* col[j+5] */
	vmovsd	40(%r8,%r11,8), %xmm13
	vmulsd	(%r9,%rbx,8), %xmm13, %xmm13

	movq	48(%rcx,%r11,8), %rbx	/* col[j+6] */
	vmovsd	48(%r8,%r11,8), %xmm14
	vmulsd	(%r9,%rbx,8), %xmm14, %xmm14

	movq	56(%rcx,%r11,8), %rbx	/* col[j+7] */
	vmovsd	56(%r8,%r11,8), %xmm15
	vmulsd	(%r9,%rbx,8), %xmm15, %xmm15

	vaddsd	%xmm8,  %xmm0, %xmm0
	vaddsd	%xmm9,  %xmm1, %xmm1
	vaddsd	%xmm10, %xmm2, %xmm2
	vaddsd	%xmm11, %xmm3, %xmm3
	vaddsd	%xmm12, %xmm4, %xmm4
	vaddsd	%xmm13, %xmm5, %xmm5
	vaddsd	%xmm14, %xmm6, %xmm6
	vaddsd	%xmm15, %xmm7, %xmm7

	addq	$8, %r11
	leaq	8(%r11), %rbx
	cmpq	%rsi, %rbx
	jle	.Lloop8

.Ltail_test:
	cmpq	%rsi, %r11
	jge	.Lreduce		/* no remainder */

	/* scalar tail: 0..7 remaining nonzeros */
	.p2align 4
.Ltail:
	movq	(%rcx,%r11,8), %rbx	/* col[j] */
	vmovsd	(%r8,%r11,8), %xmm8	/* val[j] */
	vmulsd	(%r9,%rbx,8), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Ltail

.Lreduce:
	/* fold the 8 partial sums and store y[i] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0
	vaddsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rax,8)	/* y[i] = sum */

	/* note: j (r11) == end == rowptr[i+1] == start of next row */
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lrow_loop

	popq	%rbx
.Ldone:
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
