/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 * (hist_b = #{ i : data[i] = b } for 0 <= b < nbins; 0 <= data[i] < nbins)
 *
 * GNU assembler, AT&T syntax.
 */

	.section	.text
	.globl	histogram
	.type	histogram, @function
	.p2align	4
histogram:
	/* -----------------------------------------------------------------
	 * 1) zero the output histogram (its incoming contents are undefined)
	 * ----------------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = 0                             */
	movq	%rcx, %r8		/* r8  = store pointer into hist        */
	movq	%rdx, %rax		/* rax = number of counters left to set */

.Lzero_vec:				/* clear 4 counters at a time           */
	cmpq	$4, %rax
	jb	.Lzero_tail
	vmovdqu	%ymm0, (%r8)
	addq	$32, %r8
	subq	$4, %rax
	jmp	.Lzero_vec

.Lzero_tail:				/* 0..3 counters left                   */
	testq	%rax, %rax
	jz	.Lcount
.Lzero_tail_loop:
	movq	$0, (%r8)
	addq	$8, %r8
	decq	%rax
	jnz	.Lzero_tail_loop

	/* -----------------------------------------------------------------
	 * 2) count: hist[data[i]]++   (i in rax, data[i] in r8..r11)
	 * ----------------------------------------------------------------- */
.Lcount:
	xorl	%eax, %eax		/* i = 0                                */
	.p2align	4

.Lcount4:				/* main loop, 4 elements per iteration  */
	leaq	4(%rax), %r9
	cmpq	%rdi, %r9
	ja	.Lcount1		/* fewer than 4 elements left           */
	movq	(%rsi,%rax,8), %r8
	movq	8(%rsi,%rax,8), %r9
	movq	16(%rsi,%rax,8), %r10
	movq	24(%rsi,%rax,8), %r11
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)
	addq	$4, %rax
	jmp	.Lcount4

	.p2align	4
.Lcount1:				/* tail: 0..3 elements left             */
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	incq	%rax
	jmp	.Lcount1

.Ldone:
	vzeroupper			/* avoid AVX->SSE transition penalty    */
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
