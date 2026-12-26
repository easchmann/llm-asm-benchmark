	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xor	%eax, %eax		# rax = running sum = 0
	xor	%ecx, %ecx		# rcx = i = 0
.Lloop:
	add	(%rsi,%rcx,8), %rax	# sum += a[i]
	mov	%rax, (%rdx,%rcx,8)	# out[i] = sum
	inc	%rcx			# i++
	cmp	%rdi, %rcx		# i < n ?
	jb	.Lloop
	ret
	.size	prefix_sum, .-prefix_sum
