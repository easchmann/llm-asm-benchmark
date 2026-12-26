	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, out = rdx
	xorl	%eax, %eax		# s = 0
	testq	%rdi, %rdi		# n <= 0 -> nothing to do
	jle	.Ldone

	xorl	%ecx, %ecx		# i = 0
.Lloop:
	addq	(%rsi,%rcx,8), %rax	# s = s + a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	cmpq	%rdi, %rcx
	jl	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
