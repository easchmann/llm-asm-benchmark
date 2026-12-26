	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	xor	%eax, %eax		# s = 0
	test	%rdi, %rdi
	jz	.Ldone
.Lloop:
	add	(%rsi), %rax
	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lloop
.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
