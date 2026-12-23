/*
 * spmv -- y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *
 *   rdi = nrows                  rsi = ncols (not needed)
 *   rdx = rowptr                 rcx = col
 *   r8  = val                    r9  = x
 *   y (7th argument) is at 8(%rsp) on entry.
 *
 * Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-1)
 * are used, so nothing is pushed and the stack is left untouched.
 *
 * The row sum is accumulated in strictly increasing order of k, exactly
 * like the naive C loop "s = 0.0; for (k...) s += val[k]*x[col[k]];", so
 * the results are bit-identical to that C code (including the +0.0 result
 * of an empty row).
 */

	.text
	.p2align 4
	.globl	spmv
	.type	spmv, @function
spmv:
	movq	8(%rsp), %rax		/* rax = output cursor &y[0]      */

	/* rdi  = rows left to do
	 * rdx  = rowptr cursor (advances by 8 each row)
	 * rcx  = col base, r8 = val base, r9 = x base
	 */
	.p2align 4
.Lrow:
	movq	(%rdx), %r10		/* k    = rowptr[i]               */
	movq	8(%rdx), %r11		/* kend = rowptr[i+1]             */
	addq	$8, %rdx		/* advance the rowptr cursor      */
	movq	%r11, %rsi
	subq	%r10, %rsi		/* rsi = nnz in this row          */
	je	.Lrow_zero		/* empty row -> write +0.0        */
	cmpq	$1, %rsi
	je	.Lrow_one
	cmpq	$2, %rsi
	je	.Lrow_two

	pxor	%xmm0, %xmm0		/* sum = 0.0                      */
	.p2align 4
.Linner:
	movq	(%rcx,%r10,8), %rsi	/* c      = col[k]                */
	movsd	(%r8,%r10,8), %xmm1	/* tmp    = val[k]                */
	mulsd	(%r9,%rsi,8), %xmm1	/* tmp    = tmp * x[c]            */
	addsd	%xmm1, %xmm0		/* sum   += tmp                   */
	addq	$1, %r10
	cmpq	%r11, %r10
	jne	.Linner
	/* fall through */

.Lstore:
	movsd	%xmm0, (%rax)		/* y[i] = sum                     */
.Ladvance:
	addq	$8, %rax		/* next y entry                   */
	subq	$1, %rdi		/* one row done                   */
	jnz	.Lrow
	ret

	.p2align 4
.Lrow_one:
	pxor	%xmm0, %xmm0
	movq	(%rcx,%r10,8), %rsi
	movsd	(%r8,%r10,8), %xmm1
	mulsd	(%r9,%rsi,8), %xmm1
	addsd	%xmm1, %xmm0
	jmp	.Lstore

	.p2align 4
.Lrow_two:
	pxor	%xmm0, %xmm0
	movq	(%rcx,%r10,8), %rsi
	movsd	(%r8,%r10,8), %xmm1
	mulsd	(%r9,%rsi,8), %xmm1
	addsd	%xmm1, %xmm0
	movq	8(%rcx,%r10,8), %rsi
	movsd	8(%r8,%r10,8), %xmm1
	mulsd	(%r9,%rsi,8), %xmm1
	addsd	%xmm1, %xmm0
	jmp	.Lstore

	.p2align 4
.Lrow_zero:
	movq	$0, (%rax)		/* store +0.0                     */
	jmp	.Ladvance

	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
