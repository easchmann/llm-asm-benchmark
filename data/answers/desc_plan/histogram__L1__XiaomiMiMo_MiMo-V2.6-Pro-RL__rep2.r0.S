/*
 * histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase A: zero hist[0 .. nbins-1] with AVX2/AVX/SSE2 vector stores plus an
 *          exact scalar tail, never writing past hist + 8*nbins.
 * Phase B: scalar read-modify-write increments (no scatter exists below
 *          AVX-512), 4x unrolled with an exact 0..3 element tail.
 *
 * Fix to the plan: nbins & 7 is not "already available" in rdx, it must be
 * computed with an explicit `andq $7, %rdx` before the remainder clear
 * (rdx still holds the full nbins at that point).
 */

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	/* ---------- Phase A: clear hist ---------- */
	movq	%rcx, %r8		/* r8 = write cursor into hist       */
	movq	%rdx, %r9
	shrq	$3, %r9			/* r9 = nbins >> 3  (8 words/iter)   */
	xorl	%eax, %eax		/* rax = 0                            */
	vpxor	%ymm0, %ymm0, %ymm0	/* ymm0 = 0 (xmm0 = 0 as well)       */

	testq	%r9, %r9
	je	.La_tail

.La_loop:
	vmovdqu	%ymm0, (%r8)		/* words 0..3                        */
	vmovdqu	%ymm0, 32(%r8)		/* words 4..7                        */
	addq	$64, %r8		/* 8 words                           */
	decq	%r9
	jnz	.La_loop

.La_tail:
	/* remainder = nbins & 7 words, at most 4 + 2 + 1                    */
	andq	$7, %rdx		/* t = nbins mod 8                   */
	cmpq	$4, %rdx
	jb	.La_t2
	vmovdqu	%ymm0, (%r8)		/* 4 words                           */
	addq	$32, %r8
	subq	$4, %rdx
.La_t2:
	cmpq	$2, %rdx
	jb	.La_t1
	vmovdqu	%xmm0, (%r8)		/* 2 words                           */
	addq	$16, %r8
	subq	$2, %rdx
.La_t1:
	testq	%rdx, %rdx
	je	.Lb_setup
	movq	%rax, (%r8)		/* 1 word                            */

	/* ---------- Phase B: count ---------- */
.Lb_setup:
	movq	%rdi, %r9
	shrq	$2, %r9			/* r9 = n >> 2    (4 elems/iter)     */
	andq	$3, %rdi		/* rdi = n & 3   (tail count)        */
	/* rsi still points at &data[0], rcx still at &hist[0]              */

	testq	%r9, %r9
	je	.Lb_tail

.Lb_loop:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)		/* hist[data[4k+0]]++                */
	movq	8(%rsi), %r8
	incq	(%rcx,%r8,8)		/* hist[data[4k+1]]++                */
	movq	16(%rsi), %r10
	incq	(%rcx,%r10,8)		/* hist[data[4k+2]]++                */
	movq	24(%rsi), %r11
	incq	(%rcx,%r11,8)		/* hist[data[4k+3]]++                */
	addq	$32, %rsi		/* 4 elements                        */
	decq	%r9
	jnz	.Lb_loop

.Lb_tail:
	testq	%rdi, %rdi
	je	.Ldone

.Lb_tail_loop:
	movq	(%rsi), %rax
	incq	(%rcx,%rax,8)
	addq	$8, %rsi
	decq	%rdi
	jnz	.Lb_tail_loop

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
