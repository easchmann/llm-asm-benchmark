/*
 * spmv -- sparse matrix / dense vector product (compressed sparse row)
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 *   for (i = 0; i < nrows; ++i) {
 *       double s = 0.0;
 *       for (k = rowptr[i]; k < rowptr[i+1]; ++k)
 *           s += val[k] * x[col[k]];
 *       y[i] = s;
 *   }
 *
 * System V AMD64 ABI:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8 = val, r9 = x, y on the stack.
 *
 * Inner loop for rows with >= 8 nonzeros uses 4-wide AVX2 loads of
 * val/col and a 4-lane AVX2 gather for x[col[k]]; short rows and the
 * gather tail use a plain scalar (SSE2) loop.
 */

	.text
	.p2align	4
	.globl	spmv
	.type	spmv, @function

spmv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	movq	%rdx, %r12		/* r12 = rowptr */
	movq	%rcx, %r13		/* r13 = col    */

	/*
	 * Run-time check for AVX2 and for OS support of the YMM state.
	 * On machines without AVX2 the SSE2 fallback at .Lscalar is used.
	 * (cpuid/xgetbv only clobber rax,rbx,rcx,rdx; our live values are
	 * in rdi, r8, r9, r12, r13 and on the stack.)
	 */
	movl	$0, %eax
	cpuid
	cmpl	$7, %eax		/* is leaf 7 available? */
	jb	.Lscalar

	movl	$1, %eax
	cpuid
	testl	$0x08000000, %ecx	/* ECX.27: OSXSAVE */
	je	.Lscalar
	testl	$0x10000000, %ecx	/* ECX.28: AVX */
	je	.Lscalar
	xorl	%ecx, %ecx
	xgetbv
	andl	$6, %eax		/* XMM (bit 1) and YMM (bit 2) */
	cmpl	$6, %eax
	jne	.Lscalar

	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$0x20, %ebx		/* EBX.5: AVX2 */
	je	.Lscalar

	/* ==================== AVX / AVX2 implementation ==================== */

	movq	40(%rsp), %rbx		/* rbx = y     */
	xorl	%ebp, %ebp		/* i = 0       */
	testq	%rdi, %rdi
	jz	.Lout

.Lrow:
	movq	(%r12,%rbp,8), %rcx	/* k    = rowptr[i]   */
	movq	8(%r12,%rbp,8), %r10	/* kend = rowptr[i+1] */
	leaq	8(%rcx), %rax
	cmpq	%r10, %rax
	ja	.Lsmall			/* fewer than 8 nonzeros */

	/* ---- n >= 8: four nonzeros per iteration, gather into x ---- */
	movq	%r10, %rax
	subq	%rcx, %rax		/* n = kend - k */
	andq	$-4, %rax
	addq	%rcx, %rax		/* rax = k + (n & ~3) */

	vpxor	%ymm3, %ymm3, %ymm3	/* acc = 0 */

.Lvec:
	vpcmpeqd %ymm5, %ymm5, %ymm5	/* all-ones gather mask */
	vmovupd	(%r8,%rcx,8), %ymm0	/* val[k .. k+3] */
	vmovupd	(%r13,%rcx,8), %ymm2	/* col[k .. k+3] */
	vpgatherqpd %ymm5, (%r9,%ymm2,8), %ymm1	/* x[col[k .. k+3]] */
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm3, %ymm3
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

	/* horizontal sum of the four vector accumulators */
	vextractf128 $1, %ymm3, %xmm2
	vaddpd	%xmm3, %xmm2, %xmm2	/* [a0+a2, a1+a3] */
	vpermilpd $1, %xmm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2	/* full sum in the low lane */

	/* 0..3 elements left */
	cmpq	%r10, %rcx
	jae	.Lstore
.Ltail:
	vmovsd	(%r8,%rcx,8), %xmm1
	movq	(%r13,%rcx,8), %r11
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	leaq	1(%rcx), %rcx
	cmpq	%r10, %rcx
	jb	.Ltail
	jmp	.Lstore

	/* ---- short rows (and empty rows): scalar dot product ---- */
.Lsmall:
	vpxor	%xmm2, %xmm2, %xmm2
	cmpq	%r10, %rcx
	jae	.Lstore
.Lsmall_loop:
	vmovsd	(%r8,%rcx,8), %xmm1
	movq	(%r13,%rcx,8), %r11
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	leaq	1(%rcx), %rcx
	cmpq	%r10, %rcx
	jb	.Lsmall_loop

.Lstore:
	vmovsd	%xmm2, (%rbx,%rbp,8)	/* y[i] = s */
	leaq	1(%rbp), %rbp
	cmpq	%rdi, %rbp
	jb	.Lrow

	vzeroupper
	jmp	.Lout

	/* ==================== SSE2 fallback implementation ==================== */
.Lscalar:
	movq	40(%rsp), %rbx		/* rbx = y */
	xorl	%ebp, %ebp
	testq	%rdi, %rdi
	jz	.Lout

.Ls_row:
	movq	(%r12,%rbp,8), %rcx	/* k    */
	movq	8(%r12,%rbp,8), %r10	/* kend */
	pxor	%xmm2, %xmm2
	cmpq	%r10, %rcx
	jae	.Ls_store
.Ls_loop:
	movsd	(%r8,%rcx,8), %xmm1
	movq	(%r13,%rcx,8), %r11
	mulsd	(%r9,%r11,8), %xmm1
	addsd	%xmm1, %xmm2
	leaq	1(%rcx), %rcx
	cmpq	%r10, %rcx
	jb	.Ls_loop
.Ls_store:
	movsd	%xmm2, (%rbx,%rbp,8)
	leaq	1(%rbp), %rbp
	cmpq	%rdi, %rbp
	jb	.Ls_row

.Lout:
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
