	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4
histogram:
	endbr64
	/*
	 * System V AMD64:
	 *   rdi = n        (number of long elements in data)
	 *   rsi = data     (pointer to first data element)
	 *   rdx = nbins    (number of bins)
	 *   rcx = hist     (pointer to first bin; output only)
	 *
	 * The function is a leaf: no calls, no stack use, no callee-saved
	 * registers touched (rbx, rbp, r12-r15, rsp are preserved by
	 * construction, so no prologue/epilogue is needed).
	 *
	 * Phase A: zero all nbins elements of hist.
	 * Phase B: accumulate hist[data[i]] ++ for i = 0 .. n-1.
	 * The two arrays do not overlap and are never written simultaneously.
	 */

	/* ----------------------------------------------------------------
	 * Phase A -- clear hist
	 *
	 * r11 = hist_end = rcx + nbins*8   (one-past-last byte address)
	 * r10 = running zeroing cursor, starts at rcx
	 * ymm0 = all-zero vector
	 * ---------------------------------------------------------------- */
	leaq	(%rcx,%rdx,8), %r11		/* hist_end */
	vpxor	%ymm0, %ymm0, %ymm0		/* zero vector (clears all ymm) */
	movq	%rcx, %r10			/* cursor = hist */

.Lzero_vec:
	leaq	32(%r10), %rax			/* next cursor */
	cmpq	%r11, %rax
	ja	.Lzero_tail			/* not a full 4-long block left */
	vmovdqu	%ymm0, (%r10)			/* zero 4 bins */
	movq	%rax, %r10
	jmp	.Lzero_vec

	/* remainder: nbins mod 4 elements = 0, 8, 16 or 24 bytes */
.Lzero_tail:
	cmpq	%r11, %r10
	je	.Lzero_done			/* remainder 0: nothing left */
	leaq	16(%r10), %rax
	cmpq	%r11, %rax
	ja	.Lzero_t1			/* only 8 bytes left */
	vmovdqu	%xmm0, (%r10)			/* zero 2 bins */
	movq	%rax, %r10
	cmpq	%r11, %r10
	je	.Lzero_done			/* remainder 2: done */
.Lzero_t1:
	movq	$0, (%r10)			/* zero the last bin */
.Lzero_done:

	/* ----------------------------------------------------------------
	 * Phase B -- counting
	 *
	 * r8  = number of data elements still to process (starts at n)
	 * rsi = running data cursor
	 * rcx = hist base (constant for the whole phase)
	 * ---------------------------------------------------------------- */
	movq	%rdi, %r8

	/* main loop: 4-way unrolled, 32 bytes of data per iteration */
.Lcount4:
	cmpq	$4, %r8
	jb	.Lcount_tail
	movq	(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r9
	movq	24(%rsi), %r10
	addq	$1, (%rcx,%rax,8)		/* hist[data[i+0]]++ */
	addq	$1, (%rcx,%rdx,8)		/* hist[data[i+1]]++ */
	addq	$1, (%rcx,%r9,8)		/* hist[data[i+2]]++ */
	addq	$1, (%rcx,%r10,8)		/* hist[data[i+3]]++ */
	addq	$32, %rsi
	subq	$4, %r8
	jmp	.Lcount4

	/* tail: n mod 4 elements */
.Lcount_tail:
	testq	%r8, %r8
	jz	.Ldone
	movq	(%rsi), %rax
	addq	$1, (%rcx,%rax,8)
	addq	$8, %rsi
	subq	$1, %r8
	jmp	.Lcount_tail

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
