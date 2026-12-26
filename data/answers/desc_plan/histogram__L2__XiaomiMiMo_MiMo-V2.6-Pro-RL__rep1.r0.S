	.file	"histogram.S"

/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 entry state:
 *   %rdi = n      %rsi = data      %rdx = nbins      %rcx = hist
 *
 * Phase 1: zero hist[0 .. nbins-1]      (AVX: 4 qwords per store + scalar tail)
 * Phase 2: hist[data[i]] += 1 for all i (scalar, 4 wide + scalar tail)
 *
 * Leaf function: no calls, no stack frame, no callee-saved registers used.
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ------------------------------------------------------------------
	 * Phase 1: zero the histogram (8*nbins bytes).
	 *   %rcx = hist base (kept frozen through both phases)
	 *   %r11 = running pointer through hist
	 *   %rdx = bins still to zero  ->  nbins mod 4 after the vector loop
	 *   %ymm0 = all-zero vector
	 * ------------------------------------------------------------------ */
	vpxor	%ymm0, %ymm0, %ymm0		/* zero vector, VEX encoded  */
	movq	%rcx, %r11			/* running pointer            */

	.p2align 4
.Lzero_vec:					/* while (remaining >= 4)     */
	cmpq	$4, %rdx
	jl	.Lzero_tail
	vmovdqu	%ymm0, (%r11)			/* 4 bins = 32 bytes, unaligned */
	addq	$32, %r11
	subq	$4, %rdx
	jmp	.Lzero_vec

	.p2align 4
.Lzero_tail:					/* while (remaining != 0)     */
	testq	%rdx, %rdx
	jz	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%r11)			/* one full 8-byte bin        */
	addq	$8, %r11
	subq	$1, %rdx
	jnz	.Lzero_tail_loop

.Lzero_done:
	/* ------------------------------------------------------------------
	 * Phase 2: counting.
	 *   %rcx = hist base
	 *   %rsi = running pointer into data
	 *   %rdi = elements still to process  ->  n mod 4 after the main loop
	 *   %rax, %rdx, %r8, %r9 = the four values of the current block
	 * No bounds checks: every data value is guaranteed in [0, nbins-1].
	 * ------------------------------------------------------------------ */
	.p2align 4
.Lcount_main:					/* while (remaining >= 4)     */
	cmpq	$4, %rdi
	jl	.Lcount_tail

	movq	(%rsi), %rax			/* 4 independent loads ...    */
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r8
	movq	24(%rsi), %r9
	addq	$32, %rsi

	incq	(%rcx,%rax,8)			/* ... then 4 RMW increments  */
	incq	(%rcx,%rdx,8)
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r9,8)

	subq	$4, %rdi
	jmp	.Lcount_main

	.p2align 4
.Lcount_tail:					/* while (remaining != 0)     */
	testq	%rdi, %rdi
	jz	.Ldone
.Lcount_tail_loop:
	movq	(%rsi), %rax
	addq	$8, %rsi
	incq	(%rcx,%rax,8)
	subq	$1, %rdi
	jnz	.Lcount_tail_loop

.Ldone:
	vzeroupper				/* leave AVX upper state clean */
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack, "", @progbits
