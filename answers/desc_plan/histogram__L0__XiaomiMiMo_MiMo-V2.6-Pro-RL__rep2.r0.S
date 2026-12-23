/* histogram(n, data, nbins, hist)
 *
 * Histogram of 64-bit values: zero hist[0..nbins-1], then for each element
 * i of data increment hist[data[i]].
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A (zeroing) is vectorized with AVX2 256-bit stores, with explicit
 * 128-bit and scalar 64-bit tails for nbins mod 4.
 * Phase B (counting) is a scalar read-modify-write loop, unrolled by 4,
 * with a tail loop of n mod 4 elements.  SSE2/AVX2 have no scatter store,
 * so a per-element scalar increment is the correct and cheapest approach.
 */

	.section .note.GNU-stack,"",@progbits

	.text
	.globl histogram
	.type histogram, @function
histogram:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* stable values */
	movq	%rdi, %r12		/* r12 = n            */
	movq	%rsi, %r14		/* r14 = data cursor  */
	movq	%rcx, %r13		/* r13 = hist base    */

	/* ---------------------------------------------------------------
	 * Phase A: zero hist[0 .. nbins-1]
	 * --------------------------------------------------------------- */
	movq	%rdx, %r9
	shrq	$2, %r9			/* r9  = nbins / 4    (32-byte blocks) */
	movq	%rdx, %r10
	andq	$3, %r10		/* r10 = nbins & 3    (word remainder) */

	vpxor	%ymm0, %ymm0, %ymm0	/* zero vector, also clears upper ymm */

	movq	%r13, %rcx		/* rcx = walking cursor over hist */
	testq	%r9, %r9
	je	.Lzero_tail
.Lzero_loop:
	vmovdqu	%ymm0, (%rcx)		/* store 4 zero words */
	addq	$32, %rcx
	decq	%r9
	jne	.Lzero_loop

.Lzero_tail:
	/* remainder: 0, 1, 2 or 3 words starting at cursor */
	cmpq	$2, %r10
	jl	.Lzero_rem1		/* remainder < 2 -> maybe 1 word left */
	vmovdqu	%xmm0, (%rcx)		/* store 2 zero words */
	addq	$16, %rcx
	subq	$2, %r10
.Lzero_rem1:
	testq	%r10, %r10
	je	.Lzero_done
	movq	$0, (%rcx)		/* store 1 zero word */
.Lzero_done:

	vzeroupper

	/* ---------------------------------------------------------------
	 * Phase B: increment hist[data[i]]
	 * --------------------------------------------------------------- */
	movq	%r12, %rbx
	andq	$3, %rbx		/* rbx = n & 3        (tail elements) */
	shrq	$2, %r12		/* r12 = n / 4        (4-element blocks) */

	testq	%r12, %r12
	je	.Lcount_tail
.Lcount_loop:
	movq	(%r14), %rax
	incq	(%r13,%rax,8)
	movq	8(%r14), %rax
	incq	(%r13,%rax,8)
	movq	16(%r14), %rax
	incq	(%r13,%rax,8)
	movq	24(%r14), %rax
	incq	(%r13,%rax,8)
	addq	$32, %r14
	decq	%r12
	jne	.Lcount_loop

.Lcount_tail:
	testq	%rbx, %rbx
	je	.Ldone
.Ltail_loop:
	movq	(%r14), %rax
	incq	(%r13,%rax,8)
	addq	$8, %r14
	decq	%rbx
	jne	.Ltail_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size histogram, .-histogram
