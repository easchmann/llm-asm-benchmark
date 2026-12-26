/*
 * spmv: CSR sparse matrix times dense vector.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9  = x, 8(%rsp) = y
 */
	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %r10		/* r10 = y */
	testq	%rdi, %rdi
	jle	.Ldone			/* bail out if nrows <= 0 */

	pushq	%rbx
	movq	(%rdx), %r11		/* j = rowptr[0] */
	xorl	%eax, %eax		/* i = 0 */

	.p2align 4
.Lrow_loop:
	movq	8(%rdx,%rax,8), %rsi	/* end = rowptr[i+1] */
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0 = 0 */
	vxorpd	%ymm5, %ymm5, %ymm5	/* acc1 = 0 */

	leaq	8(%r11), %rbx
	cmpq	%rsi, %rbx
	jg	.Lrem4			/* fewer than 8 nnz left in row */

	/* main loop: 8 nonzeros per iteration, two 4-wide gathers */
	.p2align 4
.Lloop8:
	vpcmpeqd %ymm4, %ymm4, %ymm4	/* gather masks = all ones */
	vpcmpeqd %ymm9, %ymm9, %ymm9
	vmovdqu	(%rcx,%r11,8), %ymm2	/* col[j+0..3] */
	vmovdqu	32(%rcx,%r11,8), %ymm6	/* col[j+4..7] */
	vgatherqpd (%r9,%ymm2,8), %ymm4, %ymm3	/* x[col[j+0..3]] */
	vgatherqpd (%r9,%ymm6,8), %ymm9, %ymm8	/* x[col[j+4..7]] */
	vmovupd	(%r8,%r11,8), %ymm1	/* val[j+0..3] */
	vmovupd	32(%r8,%r11,8), %ymm7	/* val[j+4..7] */
	vmulpd	%ymm3, %ymm1, %ymm1
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$8, %r11
	leaq	8(%r11), %rbx
	cmpq	%rsi, %rbx
	jle	.Lloop8

.Lrem4:
	leaq	4(%r11), %rbx
	cmpq	%rsi, %rbx
	jg	.Lreduce		/* fewer than 4 nnz left */
	vpcmpeqd %ymm4, %ymm4, %ymm4
	vmovdqu	(%rcx,%r11,8), %ymm2
	vgatherqpd (%r9,%ymm2,8), %ymm4, %ymm3
	vmovupd	(%r8,%r11,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11

.Lreduce:
	/* horizontal sum: acc0 + acc1 -> low lane of xmm0 */
	vaddpd	%ymm5, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* scalar tail (0..3 remaining nonzeros) */
	cmpq	%rsi, %r11
	jge	.Lstore
	.p2align 4
.Ltail:
	movq	(%rcx,%r11,8), %rbx	/* col[j] */
	vmovsd	(%r8,%r11,8), %xmm1	/* val[j] */
	vmulsd	(%r9,%rbx,8), %xmm1, %xmm1 /* val[j] * x[col[j]] */
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Ltail

.Lstore:
	vmovsd	%xmm0, (%r10,%rax,8)	/* y[i] = sum */
	/* note: j (r11) == end == rowptr[i+1] == start of next row */
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lrow_loop

	popq	%rbx
.Ldone:
	vzeroupper
	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
