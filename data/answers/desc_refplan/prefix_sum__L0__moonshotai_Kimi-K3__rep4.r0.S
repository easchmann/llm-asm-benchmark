	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   Inclusive prefix sum: out[i] = out[i-1] + a[i], out[0] = a[0].

prefix_sum:
	xorl	%eax, %eax		# rax = 0: running sum s
	xorl	%ecx, %ecx		# rcx = 0: index i
.Lloop:
	cmpq	%rdi, %rcx		# i < n ?
	jge	.Ldone
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx			# i++
	jmp	.Lloop
.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
	.section .note.GNU-stack,"",@progbits
