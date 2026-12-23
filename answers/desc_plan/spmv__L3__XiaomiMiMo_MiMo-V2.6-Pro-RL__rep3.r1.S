/*  spmv  --  CSR sparse matrix × dense vector, x86-64 / System V / AT&T

      void spmv(long nrows, long ncols,
                const long *rowptr, const long *col,
                const double *val, const double *x, double *y);

      Computes  y[i] = sum_{j = rowptr[i]}^{rowptr[i+1]-1} val[j] * x[col[j]].

      Leaf routine: no calls, no pushes, no callee-saved registers touched,
      rsp is left untouched (the y pointer is read once from 8(%rsp)).

      The x accesses are indirect through 64-bit indices; they are issued as
      scalar element loads while the summation is kept in four independent
      vector (packed) accumulators, so the loop has good instruction level
      parallelism and needs no alignment.
*/

	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function
	.p2align 4
spmv:

	/* System V AMD64 arguments:
	     rdi = nrows,  rsi = ncols,  rdx = rowptr,
	     rcx = col,    r8 = val,     r9 = x,   8(%rsp) = y            */

	leaq	(%rdx,%rdi,8), %rax	/* rax = &rowptr[nrows] = end of row loop */
	movq	8(%rsp), %r10		/* r10 = y (walking output pointer)       */
	movq	(%rdx), %rsi		/* rsi = rowptr[0]                        */
	leaq	(%r8,%rsi,8), %r8	/* r8  = &val[rowptr[0]] (walking)        */
	leaq	(%rcx,%rsi,8), %rcx	/* rcx = &col[rowptr[0]] (walking)        */

.Lrow:
	/* rdx = &rowptr[i],  r10 = &y[i],  r8/rcx walk val/col of row i   */
	vxorpd	%xmm2, %xmm2, %xmm2	/* acc 0 (lane 0 of the unwrapped sum) */
	vxorpd	%xmm3, %xmm3, %xmm3	/* acc 1                               */
	vxorpd	%xmm4, %xmm4, %xmm4	/* acc 2                               */
	vxorpd	%xmm5, %xmm5, %xmm5	/* acc 3                               */

	movq	8(%rdx), %rdi		/* rdi = rowptr[i+1]                   */
	subq	(%rdx), %rdi		/* rdi = cnt = rowptr[i+1]-rowptr[i]   */

	cmpq	$4, %rdi
	jb	.Ltail			/* row shorter than a vector group     */

	.p2align 4
.Lvec:
	/* four independent nonzeros -> four independent accumulator lanes */
	movq	(%rcx), %rsi
	vmovsd	(%r8), %xmm0
	vmulsd	(%r9,%rsi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	movq	8(%rcx), %rsi
	vmovsd	8(%r8), %xmm1
	vmulsd	(%r9,%rsi,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	movq	16(%rcx), %rsi
	vmovsd	16(%r8), %xmm0
	vmulsd	(%r9,%rsi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4

	movq	24(%rcx), %rsi
	vmovsd	24(%r8), %xmm1
	vmulsd	(%r9,%rsi,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5

	addq	$32, %r8		/* 4 * sizeof(double)                  */
	addq	$32, %rcx		/* 4 * sizeof(long)                    */
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lvec			/* exactly floor(cnt/4) iterations     */

.Ltail:
	testq	%rdi, %rdi
	je	.Lreduce
.Ltail_loop:
	movq	(%rcx), %rsi
	vmovsd	(%r8), %xmm0
	vmulsd	(%r9,%rsi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	$8, %r8
	addq	$8, %rcx
	decq	%rdi
	jne	.Ltail_loop

.Lreduce:
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)		/* y[i] = row sum */

	addq	$8, %r10		/* &y[i+1]        */
	addq	$8, %rdx		/* &rowptr[i+1]   */
	cmpq	%rax, %rdx
	jne	.Lrow			/* exactly nrows iterations */

	vzeroupper
	ret

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
