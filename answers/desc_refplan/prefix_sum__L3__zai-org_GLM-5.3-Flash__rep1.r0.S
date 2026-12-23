	.text
	.globl	prefix_sum
.type	prefix_sum, @function
prefix_sum:
	/* n in rdi, a in rsi, out in rdx */
	xor	%eax, %eax
	xor	%ecx, %ecx
.Lloop:
	cmp	%rdi, %rcx
	jae	.Ldone
	mov	(%rsi,%rcx,8), %r8
	add	%r8, %rax
	mov	%rax, (%rdx,%rcx,8)
	inc	%rcx
	jmp	.Lloop
.Ldone:
	ret
.size	prefix_sum, .-prefix_sum
	.section	.note.GNU-stack,"",@progbits
