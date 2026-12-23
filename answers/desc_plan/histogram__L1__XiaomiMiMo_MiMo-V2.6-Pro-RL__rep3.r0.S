/* histogram.S
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI:
 *   rdi = n        (>= 1)
 *   rsi = data     (pointer to long[n], values in [0, nbins-1])
 *   rdx = nbins    (>= 1)
 *   rcx = hist     (output pointer to long[nbins])
 *
 * Phase A: zero hist with 32-byte AVX stores + scalar tail.
 * Phase B: scalar histogram increments using a scaled-index memory RMW.
 *
 * Only caller-saved registers are used; no stack frame, no calls.
 */

	.file	"histogram.S"
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ----------------------------------------------------------------
	 * Phase A: set hist[0 .. nbins-1] = 0
	 *   vector width = 32 bytes = 4 longs, element size = 8 bytes
	 * ---------------------------------------------------------------- */
	vxorps	%ymm0, %ymm0, %ymm0	/* ymm0 = 0 (all 4 lanes) */

	movq	%rdx, %r8
	shrq	$2, %r8			/* r8  = chunks = nbins >> 2 */
	andq	$3, %rdx		/* rdx = tail   = nbins & 3  */

	movq	%rcx, %r10		/* r10 = running write pointer over hist */

	testq	%r8, %r8
	jz	.Lclear_tail

.Lclear_vec:
	vmovdqu	%ymm0, (%r10)		/* store 4 zeros (unaligned is fine) */
	addq	$32, %r10		/* advance 4 elements = 32 bytes */
	decq	%r8
	jnz	.Lclear_vec

.Lclear_tail:
	testq	%rdx, %rdx
	jz	.Lclear_done
	xorl	%eax, %eax		/* rax = 0 for scalar stores */
.Lclear_tail_loop:
	movq	%rax, (%r10)		/* one 64-bit zero */
	addq	$8, %r10		/* advance 1 element = 8 bytes */
	decq	%rdx
	jnz	.Lclear_tail_loop

.Lclear_done:
	/* ----------------------------------------------------------------
	 * Phase B: for i in [0, n): hist[data[i]]++
	 * ---------------------------------------------------------------- */
	leaq	(%rsi,%rdi,8), %r8	/* r8 = dataEnd = data + 8*n */
	cmpq	%r8, %rsi
	je	.Ldone			/* defensive: n == 0 */

.Lcount:
	movq	(%rsi), %r9		/* r9 = data[i]  (0 .. nbins-1) */
	incq	(%rcx,%r9,8)		/* hist[data[i]]++  (scale 8) */
	addq	$8, %rsi		/* next data element */
	cmpq	%r8, %rsi
	jne	.Lcount

.Ldone:
	vzeroupper			/* avoid AVX -> legacy SSE penalties */
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
