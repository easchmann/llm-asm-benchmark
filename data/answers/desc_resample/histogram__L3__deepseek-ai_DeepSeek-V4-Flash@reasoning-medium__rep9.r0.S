/* call-id: 021311 */
	.text
	.globl histogram
	.type histogram, @function
histogram:
	/* Save callee-saved registers we use */
	pushq	%rbx

	/* Zero out hist[0..nbins-1] */
	xorq	%r8, %r8		/* index into hist */
	pxor	%xmm0, %xmm0		/* zero vector for 2 longs */

	/* Process 2 longs at a time using SSE2 */
	cmpq	$2, %rdx
	jl	.Lzero_tail
.Lzero_loop:
	movdqu	%xmm0, (%rcx,%r8,8)
	addq	$2, %r8
	subq	$2, %rdx
	cmpq	$2, %rdx
	jge	.Lzero_loop

.Lzero_tail:
	testq	%rdx, %rdx
	je	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%rcx,%r8,8)
	incq	%r8
	decq	%rdx
	jnz	.Lzero_tail_loop
.Lzero_done:

	/* Histogram counting */
	movq	%rdi, %r8		/* remaining n */
	movq	%rsi, %r9		/* pointer into data */

	/* Unroll by 4 for counting */
	cmpq	$4, %r8
	jl	.Lcount_tail
.Lcount_4_loop:
	/* Load 4 data values */
	movq	0(%r9), %rax
	movq	8(%r9), %rbx
	movq	16(%r9), %r10
	movq	24(%r9), %r11

	/* Increment corresponding histogram bins */
	incq	(%rcx,%rax,8)
	incq	(%rcx,%rbx,8)
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)

	addq	$32, %r9
	subq	$4, %r8
	cmpq	$4, %r8
	jge	.Lcount_4_loop

.Lcount_tail:
	testq	%r8, %r8
	je	.Lcount_done
.Lcount_tail_loop:
	movq	(%r9), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %r9
	decq	%r8
	jnz	.Lcount_tail_loop

.Lcount_done:
	popq	%rbx
	ret
	.size	histogram, .-histogram
