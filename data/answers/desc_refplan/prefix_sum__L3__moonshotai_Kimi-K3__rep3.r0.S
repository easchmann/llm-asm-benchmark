	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   rcx = i (index), rax = running sum, r8 = temporary
# Uses only caller-saved registers; no stack frame needed.

prefix_sum:
	xorl	%eax, %eax		# running sum = 0
	xorl	%ecx, %ecx		# i = 0

.Lloop:
	cmpq	%rdi, %rcx		# i < n ?
	jge	.Ldone
	movq	(%rsi,%rcx,8), %r8	# r8 = a[i]
	addq	%r8, %rax		# sum += a[i] (64-bit, wraps on overflow)
	movq	%rax, (%rdx,%rcx,8)	# out[i] = sum
	incq	%rcx			# i++
	jmp	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
