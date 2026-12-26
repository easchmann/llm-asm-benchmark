	.text
	.globl	spmv
	.type	spmv, @function

spmv:
	/* Load the seventh argument, y, from the stack. */
	movq	8(%rsp), %r10

	/* rdi = rows remaining, rdx = &rowptr[i], r10 = &y[i]. */
.Lrow_loop:
	movq	(%rdx), %rax		/* k = rowptr[i] */
	movq	8(%rdx), %rsi		/* end = rowptr[i+1] */
	vxorpd	%xmm0, %xmm0, %xmm0	/* sum = 0.0 */

	cmpq	%rsi, %rax
	jge	.Lrow_done		/* Also handles empty rows. */

.Lnonzero_loop:
	movq	(%rcx,%rax,8), %r11	/* r11 = col[k] */
	vmovsd	(%r8,%rax,8), %xmm1	/* xmm1 = val[k] */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* sum += val[k] * x[col[k]] */

	incq	%rax
	cmpq	%rsi, %rax
	jl	.Lnonzero_loop

.Lrow_done:
	vmovsd	%xmm0, (%r10)		/* y[i] = sum */
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rdi
	jnz	.Lrow_loop

	ret
	.size	spmv, .-spmv
