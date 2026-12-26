/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax.
 *
 * Incoming arguments:
 *     rdi = n      number of elements in data
 *     rsi = data   pointer to n values, each in [0, nbins-1]
 *     rdx = nbins  number of bins (>= 1)
 *     rcx = hist   output array of nbins 64-bit counters
 *
 * Only caller-saved registers are used (rax, r8-r10, xmm0), no stack
 * frame is needed and no other function is called.  Unaligned SSE2
 * stores are used throughout, so no alignment of data/hist is assumed.
 */

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align	4
histogram:

	/* ---------------------------------------------------------- */
	/* Phase 1:  hist[0 .. nbins-1] = 0                           */
	/* ---------------------------------------------------------- */
	pxor	%xmm0, %xmm0		/* zeroed 128-bit vector */
	movq	%rcx, %r8		/* r8 = &hist[0] (write pointer) */
	movq	%rdx, %rax		/* rax = bins still to clear  */

.Lzero4:				/* clear 4 bins (2 stores) per pass */
	cmpq	$4, %rax
	jb	.Lzero_tail
	movdqu	%xmm0, (%r8)
	movdqu	%xmm0, 16(%r8)
	addq	$32, %r8
	subq	$4, %rax
	jmp	.Lzero4

.Lzero_tail:
	cmpq	$2, %rax
	jb	.Lzero1
	movdqu	%xmm0, (%r8)		/* clear 2 more bins */
	addq	$16, %r8
	subq	$2, %rax
.Lzero1:
	testq	%rax, %rax
	je	.Lzero_done
	movq	$0, (%r8)		/* clear the last bin */
.Lzero_done:

	/* ---------------------------------------------------------- */
	/* Phase 2:  hist[data[i]]++                                  */
	/* ---------------------------------------------------------- */
	testq	%rdi, %rdi
	jle	.Ldone
	cmpq	$4, %rdi
	jb	.Ltail

	.p2align	4
.Lloop4:				/* 4 elements per iteration */
	movq	(%rsi), %rax
	movq	8(%rsi), %r8
	movq	16(%rsi), %r9
	movq	24(%rsi), %r10
	addq	$32, %rsi
	incq	(%rcx,%rax,8)		/* four independent RMW chains */
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop4

.Ltail:					/* 0..3 elements left */
	testq	%rdi, %rdi
	je	.Ldone
.Lloop1:
	movq	(%rsi), %rax
	addq	$8, %rsi
	incq	(%rcx,%rax,8)
	subq	$1, %rdi
	jne	.Lloop1

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
