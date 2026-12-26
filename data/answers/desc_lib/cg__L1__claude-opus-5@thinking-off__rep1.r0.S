	.text
	.globl cg
cg:
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov 56(%rsp), %rax       # work
	sub $136, %rsp
	mov %rdi, %rbx
	mov %rsi, %r12
	mov %rdx, %r13
	mov %rsi, %r15
	imul %rdx, %r15
	mov %r15, %r14
	imul %rbx, %r14
	...
