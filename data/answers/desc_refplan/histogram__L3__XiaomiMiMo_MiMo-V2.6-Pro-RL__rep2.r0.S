/*
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64:  rdi = n, rsi = data, rdx = nbins, rcx = hist
 *
 * Implementation:
 *   1) zero out hist[0 .. nbins-1]   (hist is undefined on entry)
 *      done 4 longs at a time with an AVX2 32-byte zero store,
 *      plus a scalar tail
 *   2) for each data element, increment hist[data[i]]
 *      plain scalar load + memory INC (the address is data dependent),
 *      unrolled by 4 because each increment is a full read-modify-write,
 *      so executing them in any order gives the same result
 */

	.text
	.globl	histogram
	.type	histogram,@function
	.p2align 4
histogram:

	/* ---------- 1) hist[0 .. nbins-1] = 0 ---------- */
	vpxor	%ymm0, %ymm0, %ymm0		# 256 bits of zeroes
	xorl	%eax, %eax			# b = 0

	.p2align 4,,15
.Lclear_vec:
	movq	%rdx, %r8
	subq	%rax, %r8			# remaining = nbins - b
	cmpq	$4, %r8
	jb	.Lclear_scalar			# fewer than 4 bins left
	vmovdqu	%ymm0, (%rcx,%rax,8)		# hist[b .. b+3] = 0
	addq	$4, %rax
	jmp	.Lclear_vec

	.p2align 4,,15
.Lclear_scalar:
	cmpq	%rdx, %rax
	jae	.Lclear_done			# b == nbins
	movq	$0, (%rcx,%rax,8)		# full 64-bit store
	addq	$1, %rax
	jmp	.Lclear_scalar

.Lclear_done:

	/* ---------- 2) counting ---------- */
	xorl	%eax, %eax			# i = 0
	cmpq	$4, %rdi
	jb	.Lcount_tail			# short input -> scalar tail only

	movq	%rdi, %r9
	andq	$-4, %r9			# r9 = (n / 4) * 4

	.p2align 4,,15
.Lcount_unrolled:
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	movq	8(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	movq	16(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	movq	24(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	addq	$4, %rax
	cmpq	%r9, %rax
	jb	.Lcount_unrolled

	.p2align 4,,15
.Lcount_tail:					# i = rax .. n-1
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	addq	$1, %rax
	jmp	.Lcount_tail

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
