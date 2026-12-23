	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:
	/* System V AMD64 arguments:
	     rdi = nrows,  rsi = ncols,  rdx = rowptr,
	     rcx = col,    r8 = val,     r9  = x,   8(%rsp) = y
	   Computes, for i = 0 .. nrows-1:
	     y[i] = sum_{j=rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]]
	   Leaf function: no call, no push, no callee-saved register touched. */

	leaq	(%rdx,%rdi,8), %rax		/* rax = &rowptr[nrows] = end of the row loop      */
	movq	8(%rsp), %rdi			/* rdi = y                                        */
	movq	(%rdx), %rsi			/* rsi = rowptr[0]   (ncols is not needed)        */
	leaq	(%r8,%rsi,8), %r10		/* r10 = &val[rowptr[0]]                          */
	leaq	(%rcx,%rsi,8), %r11		/* r11 = &col[rowptr[0]]                          */

.Lrow:
	/* rdx = &rowptr[i], rdi = &y[i], r10 = &val[j0_i], r11 = &col[j0_i] */
	vpxor	%ymm0, %ymm0, %ymm0		/* 4-lane accumulator = 0.0                       */
	vxorpd	%xmm6, %xmm6, %xmm6		/* scalar tail accumulator = 0.0                  */
	movq	8(%rdx), %r8
	subq	(%rdx), %r8			/* r8 = cnt = rowptr[i+1] - rowptr[i]             */

	cmpq	$4, %r8
	jb	.Ltail				/* fewer than 4 nonzeros: only the scalar tail    */

	vpcmpeqd %ymm4, %ymm4, %ymm4		/* gather mask = all ones                         */
.Lvec:
	vmovdqu	(%r11), %ymm1			/* 4 column indices (int64)                       */
	vmovupd	(%r10), %ymm2			/* 4 values (double)                              */
	vpcmpeqd %ymm4, %ymm4, %ymm4		/* reload mask (gather sets it to all ones)       */
	vgatherqpd (%r9,%ymm1,8), %ymm4, %ymm3	/* ymm3 = x[col[j+0..3]]  (addr base r9, scale 8) */
	vmulpd	%ymm2, %ymm3, %ymm3		/* val * x[col]                                   */
	vaddpd	%ymm3, %ymm0, %ymm0		/* accumulate                                     */
	addq	$32, %r10			/* 4 * sizeof(double)                             */
	addq	$32, %r11			/* 4 * sizeof(long)                               */
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvec				/* exactly floor(cnt/4) vector iterations         */

.Ltail:
	testq	%r8, %r8
	je	.Lreduce                        /* nothing left (cnt mod 4 == 0)                  */
.Ltail_loop:
	movq	(%r11), %rcx			/* column index of the current nonzero            */
	vmovsd	(%r10), %xmm7			/* its value                                      */
	vmulsd	(%r9,%rcx,8), %xmm7, %xmm7	/* val * x[col]                                   */
	vaddsd	%xmm7, %xmm6, %xmm6
	addq	$8, %r10
	addq	$8, %r11
	decq	%r8
	jne	.Ltail_loop			/* exactly (cnt mod 4) iterations                 */

.Lreduce:
	vextractf128 $1, %ymm0, %xmm1		/* [a2,a3]                                        */
	vaddpd	%xmm1, %xmm0, %xmm0		/* [a0+a2, a1+a3]                                 */
	vunpckhpd %xmm0, %xmm0, %xmm1		/* [a1+a3, a1+a3]                                 */
	vaddsd	%xmm1, %xmm0, %xmm0		/* full 4-lane sum in xmm0[0]                     */
	vaddsd	%xmm6, %xmm0, %xmm0		/* plus the scalar tail sum                       */
	vmovsd	%xmm0, (%rdi)			/* y[i]                                           */

	addq	$8, %rdi			/* next y[i]                                      */
	addq	$8, %rdx			/* next rowptr[i]                                 */
	cmpq	%rax, %rdx
	jne	.Lrow				/* exactly nrows iterations                       */

	vzeroupper
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
