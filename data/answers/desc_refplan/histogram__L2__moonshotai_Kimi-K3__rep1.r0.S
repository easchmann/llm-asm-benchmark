	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
	# Loop 1: clear hist[0 .. nbins-1]
	xorl	%eax, %eax		# rax = b = 0
.Lclear:
	cmpq	%rdx, %rax		# b < nbins ?
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)	# hist[b] = 0
	incq	%rax
	jmp	.Lclear
.Lclear_done:

	# Loop 2: count occurrences
	xorl	%eax, %eax		# rax = i = 0
.Lcount:
	cmpq	%rdi, %rax		# i < n ?
	jge	.Ldone
	movq	(%rsi,%rax,8), %r8	# r8 = data[i]
	incq	(%rcx,%r8,8)		# hist[data[i]]++
	incq	%rax
	jmp	.Lcount
.Ldone:
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
