	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V: rdi = n, rsi = data, rdx = nbins, rcx = hist
	# rax = loop index, r8 = current data value (caller-saved only)

	# Loop 1: clear hist, since its initial contents are undefined
	# for (b = 0; b < nbins; b++) hist[b] = 0;
	xorl	%eax, %eax
	testq	%rdx, %rdx
	je	.Lclear_done
.Lclear_loop:
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	cmpq	%rdx, %rax
	jb	.Lclear_loop
.Lclear_done:

	# Loop 2: count
	# for (i = 0; i < n; i++) hist[data[i]]++;
	# data values are guaranteed in [0, nbins-1], so no bounds check
	xorl	%eax, %eax
	testq	%rdi, %rdi
	je	.Lcount_done
.Lcount_loop:
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lcount_loop
.Lcount_done:

	ret
	.size	histogram, .-histogram
	.section .note.GNU-stack,"",@progbits
