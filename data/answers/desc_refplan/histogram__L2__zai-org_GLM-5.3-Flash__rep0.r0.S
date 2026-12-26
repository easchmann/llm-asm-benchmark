# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx
# GNU assembler, AT&T syntax

	.text
	.globl histogram
	.type  histogram, @function
histogram:
	# ---- Loop 1: clear hist[0 .. nbins-1] ----
	xorl	%eax, %eax		# b = 0
.Lclear:
	cmpq	%rdx, %rax		# b < nbins ?
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax
	jmp	.Lclear
.Lclear_done:

	# ---- Loop 2: count occurrences ----
	xorl	%eax, %eax		# i = 0
.Lcount:
	cmpq	%rdi, %rax		# i < n ?
	jge	.Lcount_done
	movq	(%rsi,%rax,8), %r8	# v = data[i]
	incq	(%rcx,%r8,8)		# hist[v]++
	incq	%rax
	jmp	.Lcount
.Lcount_done:

	ret
	.size	histogram, .-histogram
