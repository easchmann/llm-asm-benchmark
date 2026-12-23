	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# rcx = i, rax = running sum s
	xorl	%eax, %eax		# s = 0
	xorl	%ecx, %ecx		# i = 0

.Lloop:
	cmpq	%rdi, %rcx		# compare i with n
	jge	.Ldone			# if i >= n, done
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	jmp	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
