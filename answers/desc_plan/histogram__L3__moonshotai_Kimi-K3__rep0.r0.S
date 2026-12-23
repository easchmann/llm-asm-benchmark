	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Phase A: zero hist[0 .. nbins-1]  (AVX2, 32-byte stores + scalar tail)
# Phase B: for each i, hist[data[i]] += 1  (scalar RMW, unrolled by 2)

histogram:
	# ---- Phase A: zero the histogram ----
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = 0
	xorl	%eax, %eax		# rax = 0 (zero source for scalar stores)

	movq	%rdx, %r8
	shrq	$2, %r8
	shlq	$5, %r8			# r8 = 32 * floor(nbins/4) bytes
	xorl	%r9d, %r9d		# r9 = byte offset into hist

	cmpq	%r8, %r9
	jae	.Lzero_tail		# skip vector loop if nbins < 4
	.p2align 4
.Lzero_vec:
	vmovdqu	%ymm0, (%rcx,%r9)	# hist[r9/8 .. r9/8+3] = 0
	addq	$32, %r9
	cmpq	%r8, %r9
	jb	.Lzero_vec

.Lzero_tail:				# zero the remaining nbins & 3 elements
	andl	$3, %edx		# rdx = remaining element count (0..3)
	jz	.Lcount_setup
.Lzero_scalar:
	movq	%rax, (%rcx,%r9)
	addq	$8, %r9
	subq	$1, %rdx
	jnz	.Lzero_scalar

	# ---- Phase B: count occurrences ----
.Lcount_setup:
	xorl	%r9d, %r9d		# r9 = element index i = 0
	movq	%rdi, %r10
	shrq	$1, %r10		# r10 = number of pairs = n >> 1
	jz	.Lodd_tail		# n < 2: go straight to the tail
	.p2align 4
.Lpair_loop:
	movq	(%rsi,%r9,8), %rax	# v0 = data[i]
	movq	8(%rsi,%r9,8), %r11	# v1 = data[i+1]
	addq	$1, (%rcx,%rax,8)	# hist[v0]++
	addq	$1, (%rcx,%r11,8)	# hist[v1]++
	addq	$2, %r9
	subq	$1, %r10
	jnz	.Lpair_loop

.Lodd_tail:				# handle data[n-1] when n is odd
	testl	$1, %edi
	jz	.Ldone
	movq	(%rsi,%r9,8), %rax	# r9 == n-1 here
	addq	$1, (%rcx,%rax,8)

.Ldone:
	vzeroupper			# ymm0 was dirtied; spare caller penalties
	ret

	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
