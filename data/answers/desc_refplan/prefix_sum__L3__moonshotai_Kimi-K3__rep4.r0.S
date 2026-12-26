	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xorl	%eax, %eax		# rax = running sum = 0
	xorl	%ecx, %ecx		# rcx = i = 0
.Lloop:
	addq	(%rsi,%rcx,8), %rax	# sum += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = sum
	incq	%rcx			# i++
	cmpq	%rdi, %rcx
	jb	.Lloop			# continue while i < n
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
