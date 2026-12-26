# void histogram(long n, const long *data, long nbins, long *hist)
# System V: n = rdi, data = rsi, nbins = rdx, hist = rcx

	.text
	.globl histogram
histogram:
	# Clear hist[0 .. nbins-1]
	xor	%rax, %rax
.Lclear:
	cmp	%rdx, %rax
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lclear
.Lclear_done:

	# Count: hist[data[i]]++
	xor	%rax, %rax
.Lcount:
	cmp	%rdi, %rax
	jge	.Ldone
	mov	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	inc	%rax
	jmp	.Lcount
.Ldone:
	ret
