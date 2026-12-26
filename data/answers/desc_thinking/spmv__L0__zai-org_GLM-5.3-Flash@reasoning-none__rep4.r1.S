/* ---------------------------------------------------------------------------
 * spmv - CSR sparse matrix times dense vector:  y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 (Linux):
 *   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
 *   r8  = val     r9  = x       7th argument (y) on the stack.
 *
 * Every row is summed with a plain sequential scalar loop (SSE2 only),
 * in exactly the same order as the reference C code.  No gather
 * instructions, no wide-vector reductions, no calls, no AVX-512.
 * ------------------------------------------------------------------------- */

	.text
	.globl	spmv
	.type	spmv,@function
	.p2align 4
spmv:
	endbr64
	push	%rbx			/* callee-saved %rbx holds y            */

	/* y is the 7th argument: it sits at 8(%rsp) on entry (above the
	 * return address) and at 16(%rsp) after the single push above.   */
	mov	16(%rsp), %rbx

	mov	%rdi, %r10		/* r10 = rows remaining                 */
	test	%r10, %r10
	je	.Ldone

	/* %rdx walks down rowptr: (%rdx) = rowptr[i], 8(%rdx) = rowptr[i+1] */
.Lrow_loop:
	mov	(%rdx), %rax		/* rax = k  = rowptr[i]                 */
	mov	8(%rdx), %r11		/* r11 = ke = rowptr[i+1]               */
	add	$8, %rdx
	pxor	%xmm0, %xmm0		/* s = 0.0                              */
	cmp	%r11, %rax
	jae	.Lstore			/* empty row: y[i] = 0.0                */

.Linner:
	mov	(%rcx,%rax,8), %rdi	/* rdi = col[k]                         */
	movsd	(%r8,%rax,8), %xmm1	/* xmm1 = val[k]                        */
	movsd	(%r9,%rdi,8), %xmm2	/* xmm2 = x[col[k]]                     */
	mulsd	%xmm2, %xmm1		/* xmm1 = val[k] * x[col[k]]            */
	addsd	%xmm1, %xmm0		/* s += ...                             */
	add	$1, %rax
	cmp	%r11, %rax
	jb	.Linner			/* while k < rowptr[i+1]                */

.Lstore:
	movsd	%xmm0, (%rbx)		/* y[i] = s                             */
	add	$8, %rbx
	dec	%r10
	jnz	.Lrow_loop

.Ldone:
	pop	%rbx
	ret

	.size	spmv,.-spmv
	.section .note.GNU-stack,"",@progbits
