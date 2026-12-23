	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	testq	%rdi, %rdi		# defensive: return if n <= 0
	jle	.Ldone
	xorl	%eax, %eax		# s = 0
	xorl	%ecx, %ecx		# i = 0
.Lloop:
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	cmpq	%rdi, %rcx		# i != n ?
	jne	.Lloop
.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
