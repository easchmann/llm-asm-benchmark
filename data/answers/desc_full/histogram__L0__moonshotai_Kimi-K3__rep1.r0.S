	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	xorq	%rax, %rax

.Lzero_loop:
	cmpq	%rdx, %rax
	jge	.Lcount_init
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_loop

.Lcount_init:
	xorq	%rax, %rax

.Lcount_loop:
	cmpq	%rdi, %rax
	jge	.Ldone
	movq	(%rsi,%rax,8), %rdx
	incq	(%rcx,%rdx,8)
	incq	%rax
	jmp	.Lcount_loop

.Ldone:
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
