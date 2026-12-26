	.text
	.globl	histogram
	.type	histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
	# Clear hist[0 .. nbins-1] (initial contents are undefined)
	xorl	%eax, %eax		# b = 0
.Lclear_loop:
	cmpq	%rdx, %rax
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax
	jmp	.Lclear_loop
.Lclear_done:
	# Count occurrences of each value in data[0 .. n-1]
	xorl	%eax, %eax		# i = 0
.Lcount_loop:
	cmpq	%rdi, %rax
	jge	.Lcount_done
	movq	(%rsi,%rax,8), %r8	# r8 = data[i], guaranteed 0 <= r8 < nbins
	incq	(%rcx,%r8,8)		# hist[data[i]]++
	incq	%rax
	jmp	.Lcount_loop
.Lcount_done:
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
