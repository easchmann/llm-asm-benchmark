# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64:  n = rdi, data = rsi, nbins = rdx, hist = rcx
#
# Every data[i] is guaranteed to be in [0, nbins-1], so no bounds
# checking is needed.  We simply walk the data array and increment
# the corresponding counter in hist.

	.text
	.globl histogram
	.type  histogram, @function
	.balign 16
histogram:
	# rdi = n (element count)
	# rsi = data (source array)
	# rdx = nbins (unused here, values are already known to be in range)
	# rcx = hist (destination histogram, contents undefined on entry)

	test	%rdi, %rdi
	jz	.Ldone		# n >= 1 per contract, but be safe

	xor	%r8d, %r8d	# r8 = loop index i = 0
	# Process as many whole blocks of 4 elements as possible,
	# then handle the remainder one element at a time.
	mov	%rdi, %rax
	sub	$1, %rax	# avoid overshooting when n is small
	mov	%rax, %r9
	sub	%r8, %r9	# r9 = n - 1 (last valid index)

.Lloop:
	mov	(%rsi,%r8,8), %rax	# rax = data[i]
	incq	(%rcx,%rax,8)		# hist[data[i]]++

	inc	%r8
	cmp	%rdi, %r8
	jb	.Lloop

.Ldone:
	ret
	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
