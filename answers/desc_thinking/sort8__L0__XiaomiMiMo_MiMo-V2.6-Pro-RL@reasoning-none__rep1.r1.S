	.text
	.globl sort8
	.p2align 4, 0x90
sort8:
	testq	%rdi, %rdi
	jle	.Ldone
	leaq	(%rsi, %rdi, 8), %rdi

	.p2align 4
.Lloop:
	movq	0(%rsi), %rax
	movq	8(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc1
	movq	%rax, 8(%rsi)
	movq	%rcx, 0(%rsi)
.Lc1:
	movq	16(%rsi), %rax
	movq	24(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc2
	movq	%rax, 24(%rsi)
	movq	%rcx, 16(%rsi)
.Lc2:
	movq	32(%rsi), %rax
	movq	40(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc3
	movq	%rax, 40(%rsi)
	movq	%rcx, 32(%rsi)
.Lc3:
	movq	48(%rsi), %rax
	movq	56(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc4
	movq	%rax, 56(%rsi)
	movq	%rcx, 48(%rsi)
.Lc4:
	movq	0(%rsi), %rax
	movq	16(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc5
	movq	%rax, 16(%rsi)
	movq	%rcx, 0(%rsi)
.Lc5:
	movq	8(%rsi), %rax
	movq	24(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc6
	movq	%rax, 24(%rsi)
	movq	%rcx, 8(%rsi)
.Lc6:
	movq	32(%rsi), %rax
	movq	48(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc7
	movq	%rax, 48(%rsi)
	movq	%rcx, 32(%rsi)
.Lc7:
	movq	40(%rsi), %rax
	movq	56(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc8
	movq	%rax, 56(%rsi)
	movq	%rcx, 40(%rsi)
.Lc8:
	movq	8(%rsi), %rax
	movq	16(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc9
	movq	%rax, 16(%rsi)
	movq	%rcx, 8(%rsi)
.Lc9:
	movq	40(%rsi), %rax
	movq	48(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc10
	movq	%rax, 48(%rsi)
	movq	%rcx, 40(%rsi)
.Lc10:
	movq	0(%rsi), %rax
	movq	32(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc11
	movq	%rax, 32(%rsi)
	movq	%rcx, 0(%rsi)
.Lc11:
	movq	24(%rsi), %rax
	movq	56(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc12
	movq	%rax, 56(%rsi)
	movq	%rcx, 24(%rsi)
.Lc12:
	movq	8(%rsi), %rax
	movq	40(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc13
	movq	%rax, 40(%rsi)
	movq	%rcx, 8(%rsi)
.Lc13:
	movq	16(%rsi), %rax
	movq	48(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc14
	movq	%rax, 48(%rsi)
	movq	%rcx, 16(%rsi)
.Lc14:
	movq	8(%rsi), %rax
	movq	32(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc15
	movq	%rax, 32(%rsi)
	movq	%rcx, 8(%rsi)
.Lc15:
	movq	24(%rsi), %rax
	movq	48(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc16
	movq	%rax, 48(%rsi)
	movq	%rcx, 24(%rsi)
.Lc16:
	movq	16(%rsi), %rax
	movq	32(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc17
	movq	%rax, 32(%rsi)
	movq	%rcx, 16(%rsi)
.Lc17:
	movq	24(%rsi), %rax
	movq	40(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc18
	movq	%rax, 40(%rsi)
	movq	%rcx, 24(%rsi)
.Lc18:
	movq	24(%rsi), %rax
	movq	32(%rsi), %rcx
	cmpq	%rcx, %rax
	jle	.Lc19
	movq	%rax, 32(%rsi)
	movq	%rcx, 24(%rsi)
.Lc19:
	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jb	.Lloop

.Ldone:
	ret

	.section	.note.GNU-stack,"",@progbits
