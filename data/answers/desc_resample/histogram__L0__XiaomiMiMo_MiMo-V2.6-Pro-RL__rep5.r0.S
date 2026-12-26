/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 *     for (long b = 0; b < nbins; b++)  hist[b] = 0;
 *     for (long i = 0; i < n; i++)      hist[data[i]]++;
 *
 * System V AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Only baseline x86-64 SSE2 is used (pxor / movdqu), so the code runs on
 * every x86-64 CPU; no calls are made and only caller-saved registers are
 * used, so no stack frame is needed at all.
 */

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4,,15
histogram:
	pxor	%xmm0, %xmm0		/* all-zero vector */

	/*
	 * ---------- zero hist[0 .. nbins-1] ----------
	 * 8 qwords (one cache line worth) per chunk, then a branch-tree tail
	 * of 0..7 qwords so we never store past hist[nbins-1].
	 */
	movq	%rdx, %r8		/* r8 = nbins                    */
	movq	%r8, %rax
	shrq	$3, %rax		/* rax = nbins / 8 (chunks)      */
	movq	%rcx, %r9		/* r9  = running store pointer   */
	testq	%rax, %rax
	je	.Lzero_tail

	.p2align 4
.Lzero_loop:
	movdqu	%xmm0, (%r9)
	movdqu	%xmm0, 16(%r9)
	movdqu	%xmm0, 32(%r9)
	movdqu	%xmm0, 48(%r9)
	addq	$64, %r9
	decq	%rax
	jnz	.Lzero_loop

.Lzero_tail:
	andq	$7, %r8			/* 0..7 qwords left */
	je	.Lzero_done
	testq	$4, %r8
	je	.Lz2
	movdqu	%xmm0, (%r9)
	movdqu	%xmm0, 16(%r9)
	addq	$32, %r9
.Lz2:
	testq	$2, %r8
	je	.Lz1
	movdqu	%xmm0, (%r9)
	addq	$16, %r9
.Lz1:
	testq	$1, %r8
	je	.Lzero_done
	movq	$0, (%r9)

.Lzero_done:
	/*
	 * ---------- hist[data[i]]++ ----------
	 * data[] is streamed sequentially while the scatter increments are
	 * spread over 8 loads/8 RMWs per iteration for instruction-level
	 * parallelism (independent hits to different bins retire in
	 * parallel; a collision simply resolves through store forwarding).
	 *
	 * r8 = n/8 groups, rsi = data pointer, rcx = hist base.
	 */
	movq	%rdi, %r8
	shrq	$3, %r8			/* r8 = n / 8 */
	testq	%r8, %r8
	je	.Lcount_tail

	.p2align 4
.Lcount_loop:
	movq	(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r9
	movq	24(%rsi), %r10
	incq	(%rcx,%rax,8)
	incq	(%rcx,%rdx,8)
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	movq	32(%rsi), %rax
	movq	40(%rsi), %rdx
	movq	48(%rsi), %r9
	movq	56(%rsi), %r10
	incq	(%rcx,%rax,8)
	incq	(%rcx,%rdx,8)
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	addq	$64, %rsi
	decq	%r8
	jnz	.Lcount_loop

.Lcount_tail:
	andq	$7, %rdi		/* n & 7 leftover elements */
	je	.Ldone

	.p2align 4
.Lcount_tail_loop:
	movq	(%rsi), %rdx
	incq	(%rcx,%rdx,8)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lcount_tail_loop

.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
