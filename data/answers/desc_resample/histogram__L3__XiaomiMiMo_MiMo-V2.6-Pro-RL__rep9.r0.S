	.file	"histogram.S"

	.text
	.globl	histogram
	.type	histogram, @function
	.p2align 4,,15
histogram:
	/*
	 * void histogram(long n, const long *data, long nbins, long *hist)
	 *
	 * System V AMD64 ABI:
	 *	%rdi = n      (number of elements in data)
	 *	%rsi = data   (pointer to n longs)
	 *	%rdx = nbins  (number of bins)
	 *	%rcx = hist   (pointer to nbins longs)
	 *
	 * %rcx is kept as the histogram base address for the whole
	 * function; it is used as the base of the "incq (%rcx,%rX,8)"
	 * counting operations below.
	 *
	 * Only caller-saved registers (%rax,%rcx,%rdx,%rsi,%rdi,%r8-%r11)
	 * are used, so no stack frame is needed.  No calls are made.
	 */

	/* ---------- 1. clear hist[0 .. nbins-1] ------------------------ */

	xorl	%eax, %eax		/* %rax = 0, reused as the store value */
	movq	%rcx, %r10		/* %r10 = walking pointer over hist   */
	movq	%rdx, %r8		/* %r8  = nbins                       */
	movq	%r8, %r9
	shrq	$2, %r9			/* %r9  = nbins / 4  (32-byte blocks) */
	jz	.Lzero_tail		/* nbins < 4: only scalar stores      */
	vpxor	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	vmovdqu	%ymm0, (%r10)		/* clear 4 longs per iteration        */
	addq	$32, %r10
	decq	%r9
	jnz	.Lzero_vec
.Lzero_tail:
	andl	$3, %r8d		/* %r8 = nbins % 4 leftovers          */
	jz	.Lzero_done
.Lzero_scalar:
	movq	%rax, (%r10)		/* store zero                         */
	addq	$8, %r10
	decq	%r8
	jnz	.Lzero_scalar
.Lzero_done:

	/* ---------- 2. tally the data --------------------------------- */

	movq	%rdi, %rdx		/* %rdx = elements left to process    */
	cmpq	$4, %rdx
	jb	.Lcnt_tail

	/* main loop: 4 independent loads + increments per iteration    */
.Lcnt_main:
	movq	(%rsi), %r8
	incq	(%rcx,%r8,8)		/* hist[data[i+0]]++                  */
	movq	8(%rsi), %r9
	incq	(%rcx,%r9,8)		/* hist[data[i+1]]++                  */
	movq	16(%rsi), %r10
	incq	(%rcx,%r10,8)		/* hist[data[i+2]]++                  */
	movq	24(%rsi), %r11
	incq	(%rcx,%r11,8)		/* hist[data[i+3]]++                  */
	addq	$32, %rsi
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lcnt_main

	/* remainder: 0..3 elements                                   */
.Lcnt_tail:
	testq	%rdx, %rdx
	jz	.Ldone
.Lcnt_scalar:
	movq	(%rsi), %r8
	incq	(%rcx,%r8,8)
	addq	$8, %rsi
	decq	%rdx
	jnz	.Lcnt_scalar

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
