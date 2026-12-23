/* histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64:
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase 1: zero-fill hist[0..nbins-1] with 32-byte AVX stores + scalar tail.
 * Phase 2: scalar scan of data, one read-modify-write increment per element
 *          (correct for arbitrary duplicate indices; unrolled by 2).
 *
 * Leaf function: no calls, no stack use, no callee-saved registers touched.
 */
	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* Re-home arguments before rdi and rcx are reused. */
	movq	%rcx, %r9		/* r9  = hist base (constant)        */
	movq	%rdi, %r8		/* r8  = n (phase 2 counter)         */
	movq	%r9, %rdi		/* rdi = running fill/store pointer  */
	movq	%rdx, %rcx
	shrq	$2, %rcx		/* rcx = nbins / 4 (vector blocks)   */
	xorl	%eax, %eax		/* rax = 0 for scalar tail stores    */
	vxorps	%ymm0, %ymm0, %ymm0	/* ymm0 = zero vector                */

	/* ---- Phase 1: zero hist ---- */
	testq	%rcx, %rcx
	jz	.Lfill_tail_setup
.Lfill_loop:				/* 32 zero bytes per iteration       */
	vmovdqu	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$1, %rcx
	jnz	.Lfill_loop

.Lfill_tail_setup:
	andl	$3, %edx		/* edx = nbins & 3 (0..3 leftovers)  */
	jz	.Lphase2
	movl	%edx, %ecx		/* rcx = scalar store count          */
.Lfill_tail_loop:			/* 8 zero bytes per iteration        */
	movq	%rax, (%rdi)
	addq	$8, %rdi
	subq	$1, %rcx
	jnz	.Lfill_tail_loop

	/* ---- Phase 2: count (unrolled by 2) ---- */
.Lphase2:
	cmpq	$2, %r8
	jb	.Lphase2_tail
.Lpair_loop:
	movq	(%rsi), %rax		/* index of data[cursor]             */
	movq	8(%rsi), %r10		/* index of data[cursor+1]           */
	incq	(%r9,%rax,8)		/* complete RMW per element: a       */
	incq	(%r9,%r10,8)		/* duplicate index is seen by 2nd    */
	addq	$16, %rsi
	subq	$2, %r8
	cmpq	$2, %r8
	jae	.Lpair_loop
.Lphase2_tail:				/* r8 is 0 or 1 here                 */
	testq	%r8, %r8
	jz	.Ldone
	movq	(%rsi), %rax
	incq	(%r9,%rax,8)
.Ldone:
	vzeroupper
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
