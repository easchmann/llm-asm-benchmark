/* histogram: histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A: zero hist[0 .. nbins-1] using 256-bit AVX2 stores for the bulk
 *          (nbins/4 vectors = 4 bins per store, 32-byte stride) plus at most
 *          three 8-byte stores for the leftover nbins & 3 bins.
 * Phase B: scalar data-dependent histogram update hist[data[i]] += 1,
 *          using the scaled-index addressing mode [r9 + rax*8].
 *
 * No callee-saved registers are used, no stack is used, no calls are made.
 */

	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ---------------- register setup ---------------- */
	movq	%rcx, %r9		/* r9 = hist base (kept for phase B) */
	movq	%rdx, %r10		/* r10 = nbins */
	movq	%rdx, %rcx		/* rcx = nbins */
	shrq	$2, %rcx		/* rcx = vcount = nbins/4   (vectors)  */
	andq	$3, %r10		/* r10 = tail   = nbins&3   (0..3 bins) */
	movq	%r9, %r8		/* r8  = hist write pointer */

	/* ---------------- Phase A: clear hist ---------------- */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = all zeros */

	testq	%rcx, %rcx
	jz	.Lvec_done		/* nbins < 4 -> no vector stores */
.Lvec_loop:
	vmovdqu	%ymm0, (%r8)		/* zero bins 4k,4k+1,4k+2,4k+3 */
	addq	$32, %r8
	decq	%rcx
	jnz	.Lvec_loop
.Lvec_done:
	vzeroupper

	testq	%r10, %r10
	jz	.Ltail_done		/* no leftover bins */
.Ltail_loop:
	movq	$0, (%r8)		/* zero one leftover bin */
	addq	$8, %r8
	decq	%r10
	jnz	.Ltail_loop
.Ltail_done:

	/* ---------------- Phase B: accumulate ---------------- */
	testq	%rdi, %rdi
	jz	.Ldone			/* defensive: n == 0 */
.Ldata_loop:
	movq	(%rsi), %rax		/* rax = data[i]  (0 <= rax <= nbins-1) */
	addq	$8, %rsi		/* advance data pointer, 8-byte stride */
	addq	$1, (%r9,%rax,8)	/* hist[value] += 1 */
	decq	%rdi
	jnz	.Ldata_loop

.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
