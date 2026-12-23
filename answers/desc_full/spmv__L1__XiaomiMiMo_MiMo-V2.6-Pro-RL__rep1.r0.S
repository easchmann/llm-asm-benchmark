	.file	"spmv.S"

	.text
	.p2align 4,,15
	.globl	spmv
	.type	spmv, @function
spmv:
	/*
	 * System V AMD64 ABI arguments:
	 *   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
	 *   r8  = val,  r9  = x,  y  =  7th argument, on the stack.
	 *
	 * Register usage inside the loops:
	 *   r10  = y pointer (walks through the output)
	 *   rdx  = pointer to rowptr[i]        (walks through rowptr)
	 *   rdi  = number of rows still to do
	 *   rax  = k, index into col[] and val[]
	 *   rsi  = kend = rowptr[i+1]
	 *   r11  = number of non-zeros left in the current row
	 *   rbx  = temp holding col[k]  (callee saved: pushed/popped)
	 *   xmm0..xmm3 = accumulators, xmm4 = scratch
	 */
	pushq	%rbx
	movq	16(%rsp), %r10		/* r10 = y */
	testq	%rdi, %rdi
	jle	.Ldone

	movq	(%rdx), %rax		/* rax = k = rowptr[0] */

	.p2align 4
.Lrow:
	movq	8(%rdx), %rsi		/* rsi = kend = rowptr[i+1] */
	movq	%rsi, %r11
	subq	%rax, %r11		/* r11 = non-zeros left in this row */
	xorpd	%xmm0, %xmm0		/* accumulator 0 */
	cmpq	$4, %r11
	jb	.Ltail_check

	/* --- 4-way unrolled main loop, 4 independent accumulators --- */
	xorpd	%xmm1, %xmm1
	xorpd	%xmm2, %xmm2
	xorpd	%xmm3, %xmm3

	.p2align 4
.Lunroll:
	movq	(%rcx,%rax,8), %rbx	/* idx = col[k]   */
	movsd	(%r8,%rax,8), %xmm4	/* v   = val[k]   */
	mulsd	(%r9,%rbx,8), %xmm4	/* v  *= x[idx]   */
	addsd	%xmm4, %xmm0		/* s0 += v        */

	movq	8(%rcx,%rax,8), %rbx
	movsd	8(%r8,%rax,8), %xmm4
	mulsd	(%r9,%rbx,8), %xmm4
	addsd	%xmm4, %xmm1

	movq	16(%rcx,%rax,8), %rbx
	movsd	16(%r8,%rax,8), %xmm4
	mulsd	(%r9,%rbx,8), %xmm4
	addsd	%xmm4, %xmm2

	movq	24(%rcx,%rax,8), %rbx
	movsd	24(%r8,%rax,8), %xmm4
	mulsd	(%r9,%rbx,8), %xmm4
	addsd	%xmm4, %xmm3

	addq	$4, %rax		/* k += 4                    */
	subq	$4, %r11		/* remaining -= 4            */
	cmpq	$4, %r11
	jae	.Lunroll

	/* fold the partial sums 0..3 into xmm0 */
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0

.Ltail_check:
	testq	%r11, %r11
	jz	.Lstore

	/* --- scalar tail: 1 to 3 elements, acc0 = xmm0 --- */
	.p2align 4
.Ltail:
	movq	(%rcx,%rax,8), %rbx
	movsd	(%r8,%rax,8), %xmm4
	mulsd	(%r9,%rbx,8), %xmm4
	addsd	%xmm4, %xmm0
	addq	$1, %rax
	decq	%r11
	jnz	.Ltail

.Lstore:
	movsd	%xmm0, (%r10)		/* y[i] = sum */
	addq	$8, %rdx		/* rowptr cursor -> rowptr[i+1] */
	addq	$8, %r10		/* y cursor -> &y[i+1]          */
	decq	%rdi
	jnz	.Lrow

.Ldone:
	popq	%rbx
	ret
	.size	spmv, .-spmv

	.section	.note.GNU-stack,"",@progbits
