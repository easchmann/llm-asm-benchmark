	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
#   rax = loop index, r8 = current data value
#   Only caller-saved registers are used.

histogram:
	# Loop 1: clear hist[0 .. nbins-1]
	xorl	%eax, %eax
.Lzero:
	cmpq	%rdx, %rax
	jge	.Lzero_done
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero
.Lzero_done:

	# Loop 2: for each data element, increment hist[data[i]]
	xorl	%eax, %eax
.Lcount:
	cmpq	%rdi, %rax
	jge	.Ldone
	movq	(%rsi,%rax,8), %r8	# r8 = data[i] (0 <= r8 < nbins)
	incq	(%rcx,%r8,8)		# hist[r8]++
	incq	%rax
	jmp	.Lcount
.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
