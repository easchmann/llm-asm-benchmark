# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = %rdi, a = %rsi, out = %rdx
#
# Computes inclusive prefix sums: out[i] = a[0] + a[1] + ... + a[i].
# A single scalar loop with an accumulator keeps the running sum in
# %rax. The loop has a serial carry chain dependency but no other
# bottlenecks, and works for any n >= 1 without special cases.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# running sum = 0
	xorl	%ecx, %ecx		# i = 0
.Lloop:
	addq	(%rsi,%rcx,8), %rax	# sum += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = sum
	incq	%rcx			# ++i
	cmpq	%rdi, %rcx		# while (i < n)
	jb	.Lloop
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
