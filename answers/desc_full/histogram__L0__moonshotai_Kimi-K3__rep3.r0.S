	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	movq	%rdi, %r8
	movq	%rcx, %r10
	movq	%rcx, %rdi
	movq	%rdx, %rcx
	xorl	%eax, %eax
	rep stosq
	xorl	%ecx, %ecx
.Lcount_loop:
	cmpq	%r8, %rcx
	jge	.Lcount_done
	movq	(%rsi,%rcx,8), %rax
	incq	(%r10,%rax,8)
	incq	%rcx
	jmp	.Lcount_loop
.Lcount_done:
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
