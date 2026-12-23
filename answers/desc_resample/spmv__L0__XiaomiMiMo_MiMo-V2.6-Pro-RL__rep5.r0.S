/*
 * spmv - y = A * x  for a matrix A stored in CSR format.
 *
 *   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *             const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI: rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *                     r8 = val, r9 = x, 8(%rsp) = y.
 *
 * The results are bit-identical to a round-by-round evaluation of the
 * reference loop:
 *
 *   for (i = 0; i < nrows; i++) {
 *       double s = 0.0;
 *       for (k = rowptr[i]; k < rowptr[i+1]; k++)
 *           s += val[k] * x[col[k]];
 *       y[i] = s;
 *   }
 *
 * Every product is produced by a single IEEE double multiply (vmulsd, no
 * FMA, hence exactly two roundings as in C) and the products are folded
 * into the accumulator strictly in increasing order of k (vaddsd), so the
 * summation order and therefore the rounding of every intermediate result
 * is identical to C.  The four products of a group are independent of the
 * accumulator and can therefore be computed a few instructions ahead of
 * the (ordered) additions, and four entries are handled per iteration in
 * order to cut the loop overhead; the first (n & 3) entries of a row are
 * peeled to a scalar loop.
 */

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* after 5 pushes the 7th argument (y) is at 48(%rsp) */
	movq	%rcx, %r12		/* r12 = col			*/
	movq	%r8, %r13		/* r13 = val			*/
	movq	%r9, %rbx		/* rbx = x			*/
	movq	%rdx, %r14		/* r14 = running rowptr pointer */
	movq	48(%rsp), %r15		/* r15 = running y pointer	*/
	/* rdi = nrows (rows left), rsi = ncols (unused) */

	testq	%rdi, %rdi
	jle	.Ldone

	.p2align 4
.Lrow:
	movq	(%r14), %rsi		/* rsi = rowptr[i]     */
	movq	8(%r14), %rdx		/* rdx = rowptr[i + 1] */
	addq	$8, %r14
	vxorpd	%xmm0, %xmm0, %xmm0	/* s = 0.0 */
	cmpq	%rdx, %rsi		/* signed compare, as in C */
	jge	.Lstore			/* empty row: y[i] = 0.0 */

	leaq	(%r12,%rsi,8), %r9	/* r9 = &col[a] */
	leaq	(%r13,%rsi,8), %r8	/* r8 = &val[a] */
	movq	%rdx, %rcx
	subq	%rsi, %rcx		/* rcx = n = b - a  ( >= 1 ) */
	movq	%rcx, %rax		/* rax = n */
	andq	$3, %rcx
	je	.Lgroups		/* n already a multiple of 4 */

	.p2align 4
.Lpeel:					/* scalar peel of the head of a row */
	movq	(%r9), %rdx
	vmovsd	(%r8), %xmm1
	vmulsd	(%rbx,%rdx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* s += val[k] * x[col[k]] */
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jnz	.Lpeel

.Lgroups:
	movq	%rax, %rcx
	shrq	$2, %rcx		/* rcx = n / 4	*/
	je	.Lstore			/* row shorter than 4 entries */

	.p2align 4
.Lgroup:				/* 4 non-zeros per iteration */
	movq	0(%r9), %rax		/* col[k + 0] */
	movq	8(%r9), %rdx		/* col[k + 1] */
	movq	16(%r9), %r10		/* col[k + 2] */
	movq	24(%r9), %r11		/* col[k + 3] */

	vmovsd	0(%r8), %xmm1		/* val[k + 0] */
	vmovsd	8(%r8), %xmm2		/* val[k + 1] */
	vmovsd	16(%r8), %xmm3		/* val[k + 2] */
	vmovsd	24(%r8), %xmm4		/* val[k + 3] */

	/* products are mutually independent -> compute them early */
	vmulsd	(%rbx,%rax,8), %xmm1, %xmm1
	vmulsd	(%rbx,%rdx,8), %xmm2, %xmm2
	vmulsd	(%rbx,%r10,8), %xmm3, %xmm3
	vmulsd	(%rbx,%r11,8), %xmm4, %xmm4

	/* adds must happen in increasing order of k (preserves C rounding) */
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm4, %xmm0, %xmm0

	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jnz	.Lgroup

.Lstore:
	vmovsd	%xmm0, (%r15)		/* y[i] = s */
	addq	$8, %r15
	decq	%rdi
	jnz	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
