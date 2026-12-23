	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   rax = running sum s, rcx = index i
prefix_sum:
	xorq	%rax, %rax		# s = 0
	xorq	%rcx, %rcx		# i = 0
	cmpq	%rdi, %rcx		# if n <= 0, nothing to do
	jge	.Ldone

.Lloop:
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	cmpq	%rdi, %rcx
	jl	.Lloop			# while i < n

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
