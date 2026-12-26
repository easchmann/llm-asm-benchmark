# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
# All arithmetic on 64-bit values. Values in data are guaranteed
# to lie in [0, nbins-1], so no bounds checking is needed.

	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# ---- Loop 1: zero hist[0 .. nbins-1] ----
	xorl	%eax, %eax		# b = 0
.Lclear:
	cmpq	%rdx, %rax		# compare b with nbins
	jae	.Lclear_done		# if b >= nbins, done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax			# b++
	jmp	.Lclear
.Lclear_done:

	# ---- Loop 2: count occurrences ----
	xorl	%eax, %eax		# i = 0
.Lcount:
	cmpq	%rdi, %rax		# compare i with n
	jae	.Lcount_done		# if i >= n, done
	movq	(%rsi,%rax,8), %r8	# r8 = data[i]
	incq	(%rcx,%r8,8)		# hist[data[i]]++
	incq	%rax			# i++
	jmp	.Lcount
.Lcount_done:

	retq
	.size	histogram, .-histogram
