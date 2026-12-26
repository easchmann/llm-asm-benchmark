# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx

	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Clear hist[0..nbins-1]
	xorl	%eax, %eax		# b = 0
.Lclear:
	cmpq	%rdx, %rax		# b < nbins ?
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax
	jmp	.Lclear
.Lclear_done:

	# Count occurrences
	xorl	%eax, %eax		# i = 0
.Lcount:
	cmpq	%rdi, %rax		# i < n ?
	jge	.Ldone
	movq	(%rsi,%rax,8), %r8	# r8 = data[i]
	incq	(%rcx,%r8,8)		# hist[data[i]]++
	incq	%rax
	jmp	.Lcount
.Ldone:
	ret
	.size histogram, .-histogram
