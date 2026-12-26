/* spmv.S
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * CSR sparse matrix - dense vector product.
 *   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * x86-64, System V AMD64 ABI, GNU as, AT&T syntax.
 * Uses AVX2 (4-wide vgatherqpd inner loop) + scalar VEX tail.
 *
 * Register map:
 *   rdi = nrows          rsi = ncols (unused)
 *   rdx = rowptr         rcx = col           r8 = val        r9 = x
 *   r13 = y              rbx = i             rbp = k (running nonzero index)
 *   r12 = kend = rowptr[i+1]                 rax = scratch
 *   ymm0 = row accumulator, ymm2 = val, ymm3 = col indices,
 *   ymm4 = gathered x,   ymm5 = gather mask, xmm1 = reduction temp
 */

	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	movq	40(%rsp), %r13		/* y: 7th argument (8 ret addr + 32 saved) */

	movq	(%rdx), %rbp		/* k = rowptr[0], carried across rows */
	xorq	%rbx, %rbx		/* i = 0 */

.Lrow:
	movq	8(%rdx,%rbx,8), %r12	/* kend = rowptr[i+1] */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0.0 */

	/* ---- vector inner loop: 4 nonzeros per iteration ---- */
.Lvec:
	leaq	4(%rbp), %rax
	cmpq	%rax, %r12		/* continue while kend >= k + 4 */
	jl	.Lvec_done
	vmovupd	(%r8,%rbp,8), %ymm2	/* val[k..k+3] */
	vmovdqu	(%rcx,%rbp,8), %ymm3	/* col[k..k+3] (4 x 64-bit) */
	vpcmpeqq %ymm5, %ymm5, %ymm5	/* rebuild all-ones gather mask */
	vgatherqpd %ymm5, (%r9,%ymm3,8), %ymm4	/* x[col[k..k+3]] */
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rbp
	jmp	.Lvec
.Lvec_done:

	/* ---- horizontal sum: ymm0 -> scalar in xmm0 ---- */
	vextractf128 $1, %ymm0, %xmm1	/* xmm1 = lanes 2,3 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* xmm0 = (l0+l2, l1+l3) */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* xmm1 low = l1+l3 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 low = l0+l1+l2+l3 */

	/* ---- scalar tail: 0..3 leftover nonzeros ---- */
.Ltail:
	cmpq	%r12, %rbp		/* while k < kend */
	jge	.Ltail_done
	movq	(%rcx,%rbp,8), %rax	/* col[k] */
	vmovsd	(%r8,%rbp,8), %xmm2	/* val[k] */
	vmulsd	(%r9,%rax,8), %xmm2, %xmm2	/* val[k] * x[col[k]] */
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rbp
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm0, (%r13,%rbx,8)	/* y[i] = s */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lrow			/* while i < nrows */

	vzeroupper			/* avoid AVX/SSE transition penalty */
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
