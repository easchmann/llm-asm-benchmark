	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax
	movq	%rdi, %rcx
	andq	$-2, %rcx
	pxor	%xmm2, %xmm2

	testq	%rcx, %rcx
	je	.Ltail

.Lvector_loop:
	movdqu	(%rsi,%rax,8), %xmm0
	movdqa	%xmm0, %xmm1
	pslldq	$8, %xmm1
	paddq	%xmm1, %xmm0
	paddq	%xmm2, %xmm0
	movdqu	%xmm0, (%rdx,%rax,8)
	pshufd	$0xee, %xmm0, %xmm2

	addq	$2, %rax
	cmpq	%rcx, %rax
	jb	.Lvector_loop

.Ltail:
	cmpq	%rdi, %rax
	je	.Ldone

	movq	%xmm2, %r8
	movq	(%rsi,%rax,8), %r9
	addq	%r8, %r9
	movq	%r9, (%rdx,%rax,8)

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
