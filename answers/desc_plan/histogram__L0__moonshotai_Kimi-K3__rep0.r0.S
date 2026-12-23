	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
#   No callee-saved registers are used; no stack frame.

histogram:
	# ---------------------------------------------------------------
	# Pass 1: hist[0 .. nbins-1] = 0
	# ---------------------------------------------------------------
	vxorps	%ymm0, %ymm0, %ymm0	# ymm0 = 32 zero bytes (VEX)
	movq	%rdx, %r8
	andq	$-4, %r8		# r8  = nbins & -4 (longs in vector region)
	leaq	(%rcx,%r8,8), %r9	# r9  = end of vector region
	movq	%rcx, %r10		# r10 = running store pointer
	movq	%rdx, %r11
	andq	$3, %r11		# r11 = scalar tail count (0..3)

	cmpq	%r9, %r10
	jae	.Lzero_tail_test	# skip vector loop when nbins < 4
.Lzero_vec:
	vmovdqu	%ymm0, (%r10)		# store 4 zeroed longs
	addq	$32, %r10
	cmpq	%r9, %r10
	jb	.Lzero_vec

.Lzero_tail_test:
	testq	%r11, %r11
	je	.Lzero_done
.Lzero_tail:
	movq	$0, (%r10)		# store one zeroed long
	addq	$8, %r10
	subq	$1, %r11
	jne	.Lzero_tail
.Lzero_done:

	# ---------------------------------------------------------------
	# Pass 2: for each i, hist[data[i]]++
	# ---------------------------------------------------------------
	xorl	%r8d, %r8d		# r8 = i = 0
	movq	%rdi, %r9
	andq	$-4, %r9		# r9 = n & -4 (unrolled bound)

	cmpq	%r9, %r8
	jae	.Lcount_tail_test	# skip unrolled loop when n < 4
.Lcount_unroll4:
	movq	(%rsi,%r8,8), %r10	# load four indices ...
	movq	8(%rsi,%r8,8), %r11
	movq	16(%rsi,%r8,8), %rax
	movq	24(%rsi,%r8,8), %rdx	# nbins no longer needed; rdx is free
	incq	(%rcx,%r10,8)		# ... and bump the four bins
	incq	(%rcx,%r11,8)
	incq	(%rcx,%rax,8)
	incq	(%rcx,%rdx,8)
	addq	$4, %r8
	cmpq	%r9, %r8
	jb	.Lcount_unroll4

.Lcount_tail_test:
	cmpq	%rdi, %r8
	jae	.Ldone
.Lcount_tail:
	movq	(%rsi,%r8,8), %rdx	# load one index ...
	incq	(%rcx,%rdx,8)		# ... and bump its bin
	addq	$1, %r8
	cmpq	%rdi, %r8
	jb	.Lcount_tail

.Ldone:
	vzeroupper			# ymm0 dirtied; avoid AVX->SSE penalty
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
