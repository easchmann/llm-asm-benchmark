	.file	"histogram.S"

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align	4
histogram:
	/*
	 * System V AMD64 ABI: rdi = n, rsi = data, rdx = nbins, rcx = hist
	 *
	 * Only caller-saved registers (rax, r9) are touched, so nothing has
	 * to be saved and no stack frame is created.
	 *
	 * hist is output only and undefined on entry, so it must be zeroed
	 * before counting.  Every element of data is guaranteed to lie in
	 * [0, nbins-1], hence the address in the counting loop is always a
	 * valid location inside hist.
	 */

	/* ---------- pass 1: zero hist[0 .. nbins-1] ---------- */
	xorl	%eax, %eax		/* rax = bin index */
	movq	%rdx, %r9		/* r9  = bins not yet zeroed */
	pxor	%xmm0, %xmm0		/* two zero longs per xmm store */

	.p2align	4
.Lzero4:
	cmpq	$4, %r9
	jl	.LzeroTail
	movdqu	%xmm0, (%rcx,%rax,8)		/* hist[b],   hist[b+1] */
	movdqu	%xmm0, 16(%rcx,%rax,8)		/* hist[b+2], hist[b+3] */
	addq	$4, %rax
	subq	$4, %r9
	jmp	.Lzero4

	.p2align	4
.LzeroTail:
	testq	%r9, %r9
	jz	.Lzeroed
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	decq	%r9
	jmp	.LzeroTail
.Lzeroed:

	/* ---------- pass 2: count occurrences ---------- */
	leaq	(%rsi,%rdi,8), %r9	/* r9 = one past the last data element */
	cmpq	%r9, %rsi
	jae	.Ldone			/* n == 0: not possible, but harmless */

	.p2align	4
.Lcount:
	movq	(%rsi), %rax		/* value = data[i], in [0, nbins-1] */
	addq	$8, %rsi
	incq	(%rcx,%rax,8)		/* hist[value]++ */
	cmpq	%r9, %rsi
	jb	.Lcount
.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
