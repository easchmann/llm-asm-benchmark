/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * 1) hist[0..nbins-1] = 0            (done with AVX2 32-byte stores)
 * 2) for (i = 0; i < n; i++) hist[data[i]]++
 *
 * The counting loop is unrolled 6x: all six indices are loaded first and only
 * afterwards incremented, so the load latencies overlap and several
 * read-modify-write chains are in flight at the same time.
 */

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4
histogram:
	/* rdi = n, rsi = data, rdx = nbins, rcx = hist */

	vpxor	%ymm0, %ymm0, %ymm0		/* zero vector */

	/* ---------------------------------------------------------- */
	/* Phase 1: clear the histogram                                */
	/* ---------------------------------------------------------- */
	movq	%rcx, %rax			/* rax = hist cursor       */
	movq	%rdx, %r8			/* r8  = bins left         */

	cmpq	$8, %r8
	jb	.Lzero_tail_head		/* <8 bins -> scalar only  */

	movq	%r8, %r9
	andq	$7, %r9				/* r9  = bins handled scalar */
	subq	%r9, %r8			/* r8  = 8*k                */

.Lzero_vec:
	vmovdqu	%ymm0, (%rax)			/* clear 4 bins            */
	vmovdqu	%ymm0, 32(%rax)			/* clear 4 more bins       */
	addq	$64, %rax
	subq	$8, %r8
	jne	.Lzero_vec

	movq	%r9, %r8			/* remainder -> r8         */

.Lzero_tail_head:
	testq	%r8, %r8
	je	.Lzero_done

.Lzero_tail:
	movq	$0, (%rax)
	addq	$8, %rax
	decq	%r8
	jne	.Lzero_tail

.Lzero_done:

	/* ---------------------------------------------------------- */
	/* Phase 2:  hist[data[i]]++                                   */
	/* ---------------------------------------------------------- */
	cmpq	$6, %rdi
	jb	.Ltail_head			/* n < 6: scalar tail only */

.Lloop6:
	movq	(%rsi), %rax			/* load 6 indices, latency */
	movq	8(%rsi), %r8			/* can overlap here        */
	movq	16(%rsi), %r9
	movq	24(%rsi), %r10
	movq	32(%rsi), %r11
	movq	40(%rsi), %rdx
	addq	$48, %rsi

	incq	(%rcx,%rax,8)			/* 6 independent increments */
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)
	incq	(%rcx,%rdx,8)

	subq	$6, %rdi
	cmpq	$6, %rdi
	jae	.Lloop6

.Ltail_head:					/* rdi = 0..5 remaining    */
	testq	%rdi, %rdi
	je	.Ldone

.Ltail:
	movq	(%rsi), %rax
	addq	$8, %rsi
	incq	(%rcx,%rax,8)
	decq	%rdi
	jne	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
