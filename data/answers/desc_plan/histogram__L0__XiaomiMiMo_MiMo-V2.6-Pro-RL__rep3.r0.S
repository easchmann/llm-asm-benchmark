# histogram(n, data, nbins, hist)  --  x86-64 System V (Linux, GNU as, AT&T)
#
# void histogram(long n, const long *data, long nbins, long *hist);
#
#   %rdi = n      (%rdi >= 1)
#   %rsi = data   (n qwords)
#   %rdx = nbins  (nbins >= 1)
#   %rcx = hist   (nbins qwords, output only)
#
# Cell size = 8 bytes (long, LP64).  One YMM vector = 32 bytes = 4 cells.
#
# Invariants:
#   * after Phase A: hist[j] == 0 for every j in [0, nbins)
#   * Phase B visits exactly n elements: n = 4*(n>>2) + (n&3)
#   * every access lies inside its own array:
#       data + 8*i  (i < n)   and   hist + 8*v  (v < nbins)
#   * %rsp untouched, no callee-saved register written, no calls.
#
# Addressing of a bin counter uses SIB with scale 8:
#       hist[data[i]]  ==  (%rcx,%reg,8)  where %reg holds data[i]

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# ---------------------------------------------------------------
	# Phase 0 : derive all loop bounds (no memory access yet)
	# ---------------------------------------------------------------
	vpxor	%ymm0, %ymm0, %ymm0		# zero vector (32 bytes)

	leaq	(%rcx,%rdx,8), %r9		# hist_end     = hist + nbins*8
	movq	%rdx, %r10
	andq	$-4, %r10			# nbins4       = nbins & ~3
	leaq	(%rcx,%r10,8), %r10		# hist_vec_end = hist + 8*nbins4

	# ---------------------------------------------------------------
	# Phase A : hist[0 .. nbins-1] = 0
	# ---------------------------------------------------------------
	movq	%rcx, %r8			# cursor into hist

	# A1: vector loop, floor(nbins/4) iterations of 4 cells (32 bytes)
	#     skipped entirely when nbins < 4 (bound == cursor)
.Lzero_vec:
	cmpq	%r10, %r8
	jae	.Lzero_tail
	vmovdqu	%ymm0, (%r8)			# unaligned store, no alignment assumed
	addq	$32, %r8
	jmp	.Lzero_vec

	# A2: scalar tail, nbins mod 4 iterations (0..3 cells)
.Lzero_tail:
	cmpq	%r9, %r8			# r9 = hist_end
	jae	.Lzero_done
	movq	$0, (%r8)
	addq	$8, %r8
	jmp	.Lzero_tail

.Lzero_done:
	# ---------------------------------------------------------------
	# Phase B : hist[data[i]]++  for i = 0 .. n-1
	# ---------------------------------------------------------------
	leaq	(%rsi,%rdi,8), %r9		# data_end = data + n*8
	movq	%rdi, %r10
	andq	$-4, %r10			# n4       = n & ~3
	leaq	(%rsi,%r10,8), %r10		# data_end4 = data + 8*n4

	# B1: unrolled by 4, floor(n/4) iterations (32 bytes of data each)
	#     skipped entirely when n < 4 (bound == cursor)
	#     %rdi is free here: n was already consumed
.Linc4:
	cmpq	%r10, %rsi
	jae	.Linc_tail
	movq	(%rsi), %r8			# data[4j+0]
	movq	8(%rsi), %r11			# data[4j+1]
	movq	16(%rsi), %rax			# data[4j+2]
	movq	24(%rsi), %rdi			# data[4j+3]
	incq	(%rcx,%r8,8)			# hist[data[4j+0]]++
	incq	(%rcx,%r11,8)			# hist[data[4j+1]]++
	incq	(%rcx,%rax,8)			# hist[data[4j+2]]++
	incq	(%rcx,%rdi,8)			# hist[data[4j+3]]++
	addq	$32, %rsi
	jmp	.Linc4

	# B2: scalar tail, n mod 4 iterations (0..3 elements)
.Linc_tail:
	cmpq	%r9, %rsi			# r9 = data_end
	jae	.Linc_done
	movq	(%rsi), %r11
	incq	(%rcx,%r11,8)
	addq	$8, %rsi
	jmp	.Linc_tail

.Linc_done:
	vzeroupper				# avoid AVX -> SSE transition penalty
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
