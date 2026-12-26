	.text
	.globl	spmv
	.type	spmv, @function
spmv:
	/*
	 * SpMV (CSR), x86-64 Linux, System V ABI, GNU as / AT&T syntax.
	 *
	 *   rdi = nrows                    rcx = col     r9  = x
	 *   rsi = ncols                    r8  = val     [rsp+8] = y
	 *   rdx = rowptr
	 *
	 * The row loop is executed nrows times; the inner loop is exactly the C
	 * sum loop and runs in increasing k order, so the result is bitwise the
	 * same as the reference implementation (including +0.0 for empty rows).
	 *
	 * Only caller-saved registers are used, so there is no prologue or
	 * epilogue: rsp is never modified and no callee-saved register is touched.
	 */
	movq	8(%rsp), %r10		/* r10 = y */

.Lrow:					/* one row at a time                       */
	movq	(%rdx), %r11		/* k     = rowptr[i]                       */
	movq	8(%rdx), %rsi		/* k_end = rowptr[i+1]                     */
	xorpd	%xmm0, %xmm0		/* s = 0.0                                 */

	cmpq	%rsi, %r11
	jge	.Lstore			/* empty row: store +0.0 immediately      */

.Linner:				/* s += val[k] * x[col[k]]                 */
	movq	(%rcx, %r11, 8), %rax	/* col[k]                                  */
	movsd	(%r9, %rax, 8), %xmm1	/* x[col[k]]                               */
	mulsd	(%r8, %r11, 8), %xmm1	/* val[k] * x[col[k]]                      */
	addsd	%xmm1, %xmm0		/* s += ...                                */
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Linner

.Lstore:
	movsd	%xmm0, (%r10)		/* y[i] = s                                */

	addq	$8, %rdx		/* &rowptr[i+1]                            */
	addq	$8, %r10		/* &y[i+1]                                 */
	decq	%rdi			/* rows_left--                             */
	jne	.Lrow

	ret
	.size	spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
