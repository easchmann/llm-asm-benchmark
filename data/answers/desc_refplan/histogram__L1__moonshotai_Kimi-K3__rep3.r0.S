	.text
	.globl	histogram
	.type	histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
	# ---- 1. Clear hist[0 .. nbins-1] ----
	xorl	%eax, %eax		# rax = b = 0
.Lclear_loop:
	cmpq	%rdx, %rax		# b < nbins ?
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax
	jmp	.Lclear_loop
.Lclear_done:

	# ---- 2. Count: hist[data[i]]++ for each i ----
	xorl	%eax, %eax		# rax = i = 0
.Lcount_loop:
	cmpq	%rdi, %rax		# i < n ?
	jge	.Lcount_done
	movq	(%rsi,%rax,8), %r8	# r8 = data[i]  (0 <= r8 < nbins)
	incq	(%rcx,%r8,8)		# hist[data[i]] += 1
	incq	%rax
	jmp	.Lcount_loop
.Lcount_done:

	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
