	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
	# Phase 1: zero hist[0 .. nbins-1]
	xorl	%eax, %eax			# i = 0
.Lzero_loop:
	cmpq	%rdx, %rax
	jge	.Lzero_done
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_loop
.Lzero_done:

	# Phase 2: for i in 0..n-1: hist[data[i]]++
	xorl	%eax, %eax			# i = 0
.Lcount_loop:
	cmpq	%rdi, %rax
	jge	.Lcount_done
	movq	(%rsi,%rax,8), %r8		# v = data[i]
	incq	(%rcx,%r8,8)			# hist[v]++
	incq	%rax
	jmp	.Lcount_loop
.Lcount_done:

	ret

	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
