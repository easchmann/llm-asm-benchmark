	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# Preserve the histogram base and n while setting up the zeroing loop.
	movq	%rcx, %r8		# r8 = hist
	movq	%rdi, %r9		# r9 = n

	# Zero hist[0 .. nbins-1].
	movq	%r8, %rdi
	movq	%rdx, %rcx
	xorl	%eax, %eax
	cld
	rep	stosq

	# Count the data elements. n is at least 1.
	movq	%r9, %rcx
	.p2align 4
.Ldata_loop:
	movq	(%rsi), %rdx		# data[i]
	addq	$8, %rsi
	incq	(%r8,%rdx,8)		# ++hist[data[i]]
	decq	%rcx
	jne	.Ldata_loop

	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
