	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%eax, %eax		/* running prefix sum */
	movq	%rdi, %rcx		/* number of elements remaining */

	cmpq	$4, %rcx
	jb	.Ltail

	.p2align	4
.Lloop4:
	addq	0(%rsi), %rax
	movq	%rax, 0(%rdx)
	addq	8(%rsi), %rax
	movq	%rax, 8(%rdx)
	addq	16(%rsi), %rax
	movq	%rax, 16(%rdx)
	addq	24(%rsi), %rax
	movq	%rax, 24(%rdx)

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lloop4

.Ltail:
	testq	%rcx, %rcx
	jz	.Ldone

	.p2align	4
.Ltail_loop:
	addq	(%rsi), %rax
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltail_loop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
