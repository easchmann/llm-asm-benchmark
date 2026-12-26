/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64 calling convention:
 *   rdi = n        (>= 1)
 *   rsi = data
 *   rdx = nbins    (>= 1)
 *   rcx = hist     (output only, initial contents undefined)
 *
 * Phase 1: zero hist[0..nbins-1] with 32-byte AVX stores plus a
 *          scalar qword tail.
 * Phase 2: scalar counting pass, hist[data[i]]++ for each element.
 *
 * Only caller-saved registers are used (rax, rcx, rdx, rsi, rdi,
 * r8, r9, ymm0), so no stack frame, pushes, or pops are needed.
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ---------------- Phase 1: zero histogram ---------------- */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = 0 (zeroes full register) */
	xorl	%r8d, %r8d		/* r8 = element index i = 0 */
	movq	%rdx, %r9
	andq	$-4, %r9		/* r9 = nbins rounded down to mult of 4 */

	/* Vector loop: while (r8 < r9) zero hist[r8..r8+3] */
.Lzero_vec:
	cmpq	%r9, %r8
	jae	.Lzero_scalar
	vmovdqu	%ymm0, (%rcx,%r8,8)	/* unaligned 32-byte store */
	addq	$4, %r8
	jmp	.Lzero_vec

	/* Scalar remainder: while (r8 < nbins) zero hist[r8] (0..3 iters) */
.Lzero_scalar:
	cmpq	%rdx, %r8
	jae	.Lcount_loop
	movq	$0, (%rcx,%r8,8)
	addq	$1, %r8
	jmp	.Lzero_scalar

	/* ---------------- Phase 2: counting pass ---------------- */
	/* n >= 1 is guaranteed by the contract, so the body always
	 * executes at least once and a bottom-tested loop is safe. */
.Lcount_loop:
	movq	(%rsi), %rax		/* rax = data[i], the bin index     */
	addq	$8, %rsi		/* advance data pointer             */
	addq	$1, (%rcx,%rax,8)	/* hist[rax] += 1                   */
	subq	$1, %rdi		/* --n                              */
	jnz	.Lcount_loop

	/* ---------------- Epilogue ---------------- */
	vzeroupper			/* ymm0 was dirtied; avoid AVX/SSE penalty */
	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
