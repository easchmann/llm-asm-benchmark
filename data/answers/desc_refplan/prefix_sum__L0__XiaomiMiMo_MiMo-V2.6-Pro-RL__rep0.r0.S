	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xorq	%rax, %rax		# s = 0
	xorq	%rcx, %rcx		# i = 0
	testq	%rdi, %rdi		# n >= 1 by contract, but be safe
	jle	.Ldone

.Lloop:
	movq	(%rsi,%rcx,8), %r8	# r8 = a[i]
	addq	%r8, %rax		# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
