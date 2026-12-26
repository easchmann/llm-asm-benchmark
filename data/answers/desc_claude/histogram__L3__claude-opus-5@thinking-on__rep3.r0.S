/* histogram: void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Phase 1: zero the nbins output counters (32 bytes / 4 longs at a time).
 * Phase 2: scan data, incrementing hist[data[i]].
 */

	.text
	.globl	histogram
	.type	histogram, @function
	.align	16
histogram:
	/* ---------------- Phase 1: clear hist[0 .. nbins-1] ---------------- */
	xorl	%eax, %eax			/* index i = 0            */
	vpxor	%xmm0, %xmm0, %xmm0		/* zero vector            */
	movq	%rdx, %r8
	andq	$-4, %r8			/* r8 = nbins & ~3        */
	jmp	.Lzchk

	.align	16
.Lzloop:
	vmovdqu	%ymm0, (%rcx,%rax,8)		/* 4 longs = 32 bytes     */
	addq	$4, %rax
.Lzchk:
	cmpq	%r8, %rax
	jb	.Lzloop

.Lztail:
	cmpq	%rdx, %rax
	jae	.Lzdone
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lztail

.Lzdone:
	vzeroupper

	/* ---------------- Phase 2: accumulate counts ---------------- */
	xorl	%eax, %eax			/* index i = 0            */
	movq	%rdi, %r8
	andq	$-4, %r8			/* r8 = n & ~3            */
	testq	%r8, %r8
	jz	.Ltail

	.align	16
.Lloop:
	movq	(%rsi,%rax,8), %r9
	movq	8(%rsi,%rax,8), %r10
	movq	16(%rsi,%rax,8), %r11
	movq	24(%rsi,%rax,8), %rdx
	incq	(%rcx,%r9,8)
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)
	incq	(%rcx,%rdx,8)
	addq	$4, %rax
	cmpq	%r8, %rax
	jb	.Lloop

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	(%rsi,%rax,8), %r9
	incq	(%rcx,%r9,8)
	incq	%rax
	jmp	.Ltail

.Ldone:
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
