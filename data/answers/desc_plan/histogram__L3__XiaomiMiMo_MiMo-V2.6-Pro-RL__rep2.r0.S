	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V arguments:
	#   %rdi = n      (>= 1)
	#   %rsi = data   (pointer to n longs)
	#   %rdx = nbins  (>= 1)
	#   %rcx = hist   (pointer to nbins longs, output)
	#
	# Register map:
	#   %rsi = data base  (constant)
	#   %rcx = hist base  (constant)
	#   %rdi = n          (constant during pass 2 setup)
	#   %rdx = loop counter (q in pass 1, m in pass 2)
	#   %r10 = remainder  (nbins&3 in pass 1, n&3 in pass 2)
	#   %r8  = drifting pointer (hist in pass 1, data in pass 2)
	#   %rax = loaded bin value in pass 2
	#   %ymm0 = zero vector (pass 1)

	# ---------------------------------------------------------------
	# Pass 1: zero out hist[0 .. nbins-1]
	# ---------------------------------------------------------------
	movq	%rdx, %r10		# r10 = nbins
	andq	$3, %r10		# r10 = nbins & 3   (scalar tail count)
	shrq	$2, %rdx		# rdx = nbins >> 2  (vector iterations)

	vpxor	%ymm0, %ymm0, %ymm0	# 32 zero bytes
	movq	%rcx, %r8		# r8 = hist

	testq	%rdx, %rdx
	jz	.Lzero_tail

	.p2align 4
.Lzero_vec:
	vmovdqu	%ymm0, (%r8)		# zero 4 longs
	addq	$32, %r8
	decq	%rdx
	jnz	.Lzero_vec

.Lzero_tail:
	testq	%r10, %r10
	jz	.Lcount_setup

	.p2align 4
.Lzero_tail_loop:
	movq	$0, (%r8)		# zero one long
	addq	$8, %r8
	decq	%r10
	jnz	.Lzero_tail_loop

	# ---------------------------------------------------------------
	# Pass 2: for each data[i], ++hist[data[i]]
	# ---------------------------------------------------------------
.Lcount_setup:
	movq	%rdi, %r10
	andq	$3, %r10		# r10 = n & 3      (scalar tail count)
	shrq	$2, %rdi
	movq	%rdi, %rdx		# rdx = n >> 2     (block iterations)

	movq	%rsi, %r8		# r8 = data

	testq	%rdx, %rdx
	jz	.Lcount_tail

	.p2align 4
.Lcount_blk:
	movq	(%r8), %rax
	incq	(%rcx, %rax, 8)
	movq	8(%r8), %rax
	incq	(%rcx, %rax, 8)
	movq	16(%r8), %rax
	incq	(%rcx, %rax, 8)
	movq	24(%r8), %rax
	incq	(%rcx, %rax, 8)
	addq	$32, %r8
	decq	%rdx
	jnz	.Lcount_blk

.Lcount_tail:
	testq	%r10, %r10
	jz	.Ldone

	.p2align 4
.Lcount_tail_loop:
	movq	(%r8), %rax
	incq	(%rcx, %rax, 8)
	addq	$8, %r8
	decq	%r10
	jnz	.Lcount_tail_loop

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
