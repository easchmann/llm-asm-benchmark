	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# rax = running sum, rcx = index i, r8 = load temporary
	xorl	%eax, %eax		# rax = 0
	xorl	%ecx, %ecx		# i = 0

.Lloop:
	cmpq	%rdi, %rcx
	jge	.Ldone			# i >= n -> finished
	movq	(%rsi,%rcx,8), %r8	# r8 = a[i]
	addq	%r8, %rax		# sum += a[i]  (wraps on overflow)
	movq	%rax, (%rdx,%rcx,8)	# out[i] = sum
	incq	%rcx			# i++
	jmp	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
