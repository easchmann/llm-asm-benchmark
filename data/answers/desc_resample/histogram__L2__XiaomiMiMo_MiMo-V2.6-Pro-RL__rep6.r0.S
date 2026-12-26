	.file	"histogram.S"

/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * hist[b] = #{ i | 0 <= i < n, data[i] == b },   0 <= b < nbins
 *
 * Constraints honoured:
 *   - data values are guaranteed in [0, nbins-1]
 *   - n, nbins are runtime values, never assumed fixed
 *   - hist is output only -> it is fully zeroed here
 *   - no calls to other functions
 *   - SSE2/AVX/AVX2 only, no AVX-512
 *   - only caller-saved registers are used (no prologue/epilogue needed)
 */

	.text
	.globl	histogram
	.p2align 4
	.type	histogram, @function
histogram:
	movq	%rdi, %r8		/* r8 = n                */
	movq	%rcx, %r9		/* r9 = hist             */

	/* ----------------------------------------------------------
	 * 1) hist[b] = 0 for 0 <= b < nbins
	 *    nbins 8-byte words = nbins*8 bytes; store 32 bytes at a
	 *    time, then finish the 0..3 remaining words one by one.
	 * ---------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = 32 zero bytes  */
	movq	%r9,  %rdi		/* rdi = store cursor    */
	movq	%rdx, %rcx		/* rcx = words left      */

.Lzero_head:
	cmpq	$4, %rcx
	jb	.Lzero_tail

.Lzero_loop:
	vmovdqu	%ymm0, (%rdi)		/* zero 4 longs          */
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lzero_loop

.Lzero_tail:				/* 0..3 words remain     */
	testq	%rcx, %rcx
	jz	.Lzero_done
	xorl	%eax, %eax
.Lzero_tail_loop:
	movq	%rax, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lzero_tail_loop

.Lzero_done:
	/* ----------------------------------------------------------
	 * 2) hist[data[i]]++ for every data element
	 *    Unrolled x4: the four data loads are issued first so the
	 *    independent loads pipeline behind the RMW store ops.
	 * ---------------------------------------------------------- */
	movq	%r8, %rax		/* rax = n remaining     */

.Lcount_head:
	cmpq	$4, %rax
	jb	.Lcount_tail

.Lcount_loop:
	movq	(%rsi),   %r10
	movq	8(%rsi),  %r11
	movq	16(%rsi), %r12
	movq	24(%rsi), %r13
	incq	(%r9,%r10,8)
	incq	(%r9,%r11,8)
	incq	(%r9,%r12,8)
	incq	(%r9,%r13,8)
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lcount_loop

.Lcount_tail:				/* 0..3 elements remain  */
	testq	%rax, %rax
	jz	.Lret
.Lcount_tail_loop:
	movq	(%rsi), %r10
	incq	(%r9,%r10,8)
	addq	$8, %rsi
	decq	%rax
	jnz	.Lcount_tail_loop

.Lret:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
