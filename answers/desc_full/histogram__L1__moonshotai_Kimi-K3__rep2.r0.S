	.text
	.p2align	4
	.globl	histogram
	.type	histogram, @function

histogram:
	/* System V arguments:
	 *   rdi = n
	 *   rsi = data
	 *   rdx = nbins
	 *   rcx = hist
	 */

	movq	%rcx, %r8		/* preserve hist base */
	movq	%rdx, %r9		/* number of bins still to zero */
	pxor	%xmm0, %xmm0

	/* Zero hist, eight elements per iteration. */
	cmpq	$8, %r9
	jb	.Lzero_pair_check

	.p2align	4
.Lzero_8:
	movdqu	%xmm0, 0(%rcx)
	movdqu	%xmm0, 16(%rcx)
	movdqu	%xmm0, 32(%rcx)
	movdqu	%xmm0, 48(%rcx)
	addq	$64, %rcx
	subq	$8, %r9
	cmpq	$8, %r9
	jae	.Lzero_8

.Lzero_pair_check:
	cmpq	$2, %r9
	jb	.Lzero_tail

	.p2align	4
.Lzero_2:
	movdqu	%xmm0, (%rcx)
	addq	$16, %rcx
	subq	$2, %r9
	cmpq	$2, %r9
	jae	.Lzero_2

.Lzero_tail:
	testq	%r9, %r9
	je	.Lzero_done
	movq	$0, (%rcx)

.Lzero_done:
	movq	%rdi, %r11		/* elements still to process */

	/* Process four data elements per iteration. */
	cmpq	$4, %r11
	jb	.Lcount_tail

	.p2align	4
.Lcount_4:
	movq	0(%rsi), %rax
	movq	8(%rsi), %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %rdi

	addq	$1, (%r8,%rax,8)
	addq	$1, (%r8,%r9,8)
	addq	$1, (%r8,%r10,8)
	addq	$1, (%r8,%rdi,8)

	addq	$32, %rsi
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lcount_4

.Lcount_tail:
	testq	%r11, %r11
	je	.Ldone

	.p2align	4
.Lcount_1:
	movq	(%rsi), %rax
	addq	$1, (%r8,%rax,8)
	addq	$8, %rsi
	subq	$1, %r11
	jne	.Lcount_1

.Ldone:
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
