/* void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 argument registers:
 *   rdi = n        (n >= 1)
 *   rsi = data     (n elements, each in [0, nbins-1])
 *   rdx = nbins    (nbins >= 1)
 *   rcx = hist     (nbins elements, output only, undefined on entry)
 *
 * Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi, r8, ymm0),
 * so there is no prologue/epilogue and no callee-saved state to restore.
 */
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ----------------------------------------------------------------
	 * Pass A: zero hist[0 .. nbins-1]
	 * ---------------------------------------------------------------- */
	vpxor	%xmm0, %xmm0, %xmm0	/* ymm0 = 0 (VEX xor clears all 256 bits) */

	movq	%rdx, %r8
	andq	$-4, %r8		/* r8 = nbins rounded down to a multiple of 4 */

	xorl	%eax, %eax		/* rax = bin index = 0 */

	/* Vector loop: zero 4 longs (32 bytes) per iteration.
	 * Guarded: runs 0 times when nbins < 4 (r8 == 0). */
.Lvec_loop:
	cmpq	%r8, %rax
	jae	.Lvec_done
	vmovdqu	%ymm0, (%rcx,%rax,8)	/* hist[rax..rax+3] = 0 */
	addq	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:

	/* Scalar remainder: zero the last nbins % 4 slots (0..3 iterations). */
.Lrem_loop:
	cmpq	%rdx, %rax
	jae	.Lrem_done
	movq	$0, (%rcx,%rax,8)	/* hist[rax] = 0 */
	incq	%rax
	jmp	.Lrem_loop
.Lrem_done:

	vzeroupper			/* leave clean upper-vector state for caller */

	/* ----------------------------------------------------------------
	 * Pass B: for i in [0, n): hist[data[i]]++
	 *
	 * Kept scalar: the store address is data-dependent (a scatter).
	 * incq-to-memory is one instruction per element and handles
	 * duplicate bin indices correctly by serializing through
	 * store-to-load forwarding.
	 *
	 * Bottom-tested loop entered directly: n >= 1 is guaranteed,
	 * so the body always executes at least once.
	 * ---------------------------------------------------------------- */
	xorl	%eax, %eax		/* rax = i = 0 */
.Lcount_loop:
	movq	(%rsi,%rax,8), %r8	/* r8 = data[i]  (0 <= r8 < nbins) */
	incq	(%rcx,%r8,8)		/* hist[data[i]]++ */
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lcount_loop		/* loop while i < n */

	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
