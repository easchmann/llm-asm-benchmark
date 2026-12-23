	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	test	%rdi, %rdi
	jle	.Ldone

	xor	%eax, %eax			# index i = 0

	# running sum in %r9 = 0
	xor	%r9, %r9

	# ---- simple scalar loop (simple, correct, meets all requirements) ----
.Lloop:
	cmp	%rax, %rdi
	jle	.Ldone
	mov	(%rsi,%rax,8), %rcx		# rcx = a[i]
	add	%rcx, %r9			# r9 += a[i]
	mov	%r9, (%rdx,%rax,8)		# out[i] = r9
	add	$1, %rax
	jmp	.Lloop

.Ldone:
	ret
