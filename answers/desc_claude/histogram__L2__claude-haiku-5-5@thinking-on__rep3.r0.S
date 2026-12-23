	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
	# ---- Phase 1: zero hist[0 .. nbins-1] ----
	vpxor	%ymm0, %ymm0, %ymm0
	leaq	-4(%rdx), %r10		# r10 = nbins - 4 (may be negative)
	xorl	%r9d, %r9d		# r9 = index

.Lzero_vec:
	cmpq	%r10, %r9
	jg	.Lzero_tail		# exit when index > nbins-4
	vmovdqu	%ymm0, (%rcx,%r9,8)	# store 4 zeroed longs
	addq	$4, %r9
	jmp	.Lzero_vec

.Lzero_tail:
	cmpq	%rdx, %r9
	jge	.Lzero_done
	movq	$0, (%rcx,%r9,8)
	incq	%r9
	jmp	.Lzero_tail

.Lzero_done:
	vzeroupper

	# ---- Phase 2: count ----
	testq	%rdi, %rdi
	jle	.Ldone
	xorl	%r9d, %r9d		# i = 0

.Lcount:
	movq	(%rsi,%r9,8), %rax	# b = data[i]
	incq	(%rcx,%rax,8)		# hist[b]++
	incq	%r9
	cmpq	%rdi, %r9
	jl	.Lcount

.Ldone:
	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
