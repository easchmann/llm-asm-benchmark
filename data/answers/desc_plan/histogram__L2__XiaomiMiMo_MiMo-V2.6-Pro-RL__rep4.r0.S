/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 ABI: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A : zero hist[0 .. nbins-1] (hist is output-only, so untouched bins
 *           must be 0)  -- AVX 32-byte zero stores + scalar tail.
 * Phase B : for each data[i], do ++hist[data[i]]  (data values are guaranteed
 *           to be in [0, nbins-1], so no range check is needed).
 *
 * Only caller-saved GPRs (rax, rdx, r8-r11) and ymm0 are clobbered; rdi, rsi,
 * rcx keep their meaning, no callee-saved register, no stack, no calls.
 */

	.text
	.globl	histogram
	.type	histogram,@function
	.p2align 4
histogram:
	/* ---------------- Phase A: zero the hist array ---------------- */

	vpxor	%ymm0, %ymm0, %ymm0		/* ymm0 = 32 zero bytes */

	movq	%rcx, %r9			/* r9 = cursor into hist   */
	movq	%rdx, %r8
	shrq	$2, %r8				/* r8  = nbins >> 2 (full 32-byte groups) */
	testq	%r8, %r8
	je	.Lzero_tail

.Lzero_vec:					/* zero 4 bins per iteration */
	vmovdqu	%ymm0, (%r9)			/* unaligned 32-byte store  */
	addq	$32, %r9
	decq	%r8
	jnz	.Lzero_vec

.Lzero_tail:
	movq	%rdx, %r8
	andq	$3, %r8				/* r8  = nbins & 3 leftover bins */
	je	.Lzero_done

.Lzero_tail_loop:				/* 1..3 scalar zero stores */
	movq	$0, (%r9)
	addq	$8, %r9
	decq	%r8
	jnz	.Lzero_tail_loop

.Lzero_done:
	/* ---------------- Phase B: count the data ---------------- */

	movq	%rsi, %r9			/* r9 = cursor into data   */
	movq	%rdi, %r8
	shrq	$2, %r8				/* r8 = n >> 2 (4-element groups) */
	testq	%r8, %r8
	je	.Lcount_tail

	.p2align 4
.Lcount4:					/* 4 elements per iteration */
	movq	(%r9), %rax
	movq	8(%r9), %rdx
	movq	16(%r9), %r10
	movq	24(%r9), %r11
	incq	(%rcx,%rax,8)			/* ++hist[data[i+0]] */
	incq	(%rcx,%rdx,8)			/* ++hist[data[i+1]] */
	incq	(%rcx,%r10,8)			/* ++hist[data[i+2]] */
	incq	(%rcx,%r11,8)			/* ++hist[data[i+3]] */
	addq	$32, %r9
	decq	%r8
	jnz	.Lcount4

.Lcount_tail:					/* r9 already points at the next element */
	movq	%rdi, %r8
	andq	$3, %r8				/* r8 = n & 3 remaining elements */
	je	.Ldone

.Lcount1:
	movq	(%r9), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %r9
	decq	%r8
	jnz	.Lcount1

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
