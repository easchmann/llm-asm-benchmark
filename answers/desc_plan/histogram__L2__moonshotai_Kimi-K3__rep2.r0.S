/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A: zero nbins qwords of hist with 16-byte SSE2 stores
 *          plus one scalar qword store for an odd nbins.
 * Phase B: scalar pass over data, incrementing hist[data[i]],
 *          unrolled by 4 with a scalar tail.  Vectorization of the
 *          accumulation is impossible without AVX-512 scatter /
 *          conflict detection, so SSE2 is used only for zeroing.
 *
 * Clobbers only caller-saved registers (rax, rcx, rdx, rsi, rdi,
 * r8-r11, xmm0); no stack usage; legacy SSE encoding only, so no
 * vzeroupper is required before ret.
 */

	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	/* ---------------- Phase A: zero hist[0 .. nbins-1] -------- */
	pxor	%xmm0, %xmm0		/* 16 zero bytes */
	movq	%rcx, %r8		/* r8 = write cursor = hist */
	movq	%rdx, %r9
	shrq	$1, %r9			/* r9 = nbins >> 1 (qword pairs) */
	testq	%r9, %r9
	jz	.Lzero_rem

	.p2align 4
.Lzero_loop:
	movdqu	%xmm0, (%r8)		/* zero bins 2k and 2k+1 (unaligned) */
	addq	$16, %r8
	subq	$1, %r9
	jnz	.Lzero_loop

.Lzero_rem:
	testb	$1, %dl			/* odd nbins? */
	jz	.Lzero_done
	movq	$0, (%r8)		/* zero final bin nbins-1 */
.Lzero_done:

	/* ---------------- Phase B: accumulate -------------------- */
	movq	%rdi, %r10
	shrq	$2, %r10		/* r10 = n >> 2 (groups of 4) */
	movq	%rdi, %r11
	andq	$3, %r11		/* r11 = n & 3 (tail count) */
	testq	%r10, %r10
	jz	.Ltail_test

	.p2align 4
.Lmain_loop:
	movq	(%rsi), %rax		/* load 4 bin indices first, */
	movq	8(%rsi), %rdx		/* then apply 4 read-modify-write */
	movq	16(%rsi), %r8		/* increments (duplicates just */
	movq	24(%rsi), %r9		/* serialize, staying correct)   */
	incq	(%rcx,%rax,8)		/* hist[data[4j+0]]++ */
	incq	(%rcx,%rdx,8)		/* hist[data[4j+1]]++ */
	incq	(%rcx,%r8,8)		/* hist[data[4j+2]]++ */
	incq	(%rcx,%r9,8)		/* hist[data[4j+3]]++ */
	addq	$32, %rsi
	subq	$1, %r10
	jnz	.Lmain_loop

.Ltail_test:
	testq	%r11, %r11
	jz	.Ldone

	.p2align 4
.Ltail_loop:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)		/* hist[data[i]]++ */
	addq	$8, %rsi
	subq	$1, %r11
	jnz	.Ltail_loop

.Ldone:
	ret

	.size	histogram, .-histogram

/* call-id: 652481 */
